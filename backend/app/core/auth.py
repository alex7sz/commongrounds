import time
import uuid
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta

import httpx
import jwt
from fastapi import Depends, Header
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.db import get_session
from app.modules.users.models import User

APPLE_KEYS_URL = "https://appleid.apple.com/auth/keys"
APPLE_ISSUER = "https://appleid.apple.com"
KEYS_TTL_SECONDS = 3600
ACCESS_TOKEN_TTL = timedelta(days=7)


class AuthError(Exception):
    pass


@dataclass(frozen=True)
class AppleClaims:
    sub: str
    email: str | None = None


# Simple in-memory cache: {"jwks": <dict>, "fetched_at": <monotonic seconds>}
_keys_cache: dict = {}


def _fetch_apple_keys() -> dict:
    resp = httpx.get(APPLE_KEYS_URL, timeout=10)
    resp.raise_for_status()
    return resp.json()


def _apple_jwks() -> dict:
    now = time.monotonic()
    if not _keys_cache or now - _keys_cache["fetched_at"] > KEYS_TTL_SECONDS:
        _keys_cache["jwks"] = _fetch_apple_keys()
        _keys_cache["fetched_at"] = now
    return _keys_cache["jwks"]


def verify_apple_token(identity_token: str) -> AppleClaims:
    try:
        kid = jwt.get_unverified_header(identity_token).get("kid")
        jwk = next((k for k in _apple_jwks()["keys"] if k.get("kid") == kid), None)
        if jwk is None:
            raise AuthError("unknown signing key")
        key = jwt.PyJWK(jwk).key
        claims = jwt.decode(
            identity_token,
            key,
            algorithms=["RS256"],
            audience=settings.apple_bundle_id,
            issuer=APPLE_ISSUER,
            options={"require": ["exp", "sub"]},
        )
    except AuthError:
        raise
    except (jwt.PyJWTError, httpx.HTTPError, KeyError, ValueError) as exc:
        raise AuthError(str(exc)) from exc
    return AppleClaims(sub=claims["sub"], email=claims.get("email"))


def create_access_token(user_id: uuid.UUID) -> str:
    expires = datetime.now(UTC) + ACCESS_TOKEN_TTL
    return jwt.encode({"sub": str(user_id), "exp": expires}, settings.jwt_secret, algorithm="HS256")


def current_user(
    authorization: str | None = Header(default=None),
    session: Session = Depends(get_session),
):
    scheme, _, token = (authorization or "").partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise AuthError("missing bearer token")
    try:
        claims = jwt.decode(
            token, settings.jwt_secret, algorithms=["HS256"], options={"require": ["exp", "sub"]}
        )
        user_id = uuid.UUID(claims["sub"])
    except (jwt.PyJWTError, ValueError) as exc:
        raise AuthError(str(exc)) from exc
    user = session.get(User, user_id)
    if user is None:
        raise AuthError("unknown user")
    return user
