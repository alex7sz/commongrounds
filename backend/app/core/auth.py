import time
import uuid
import base64
import hashlib
import hmac
import os
import secrets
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


def hash_password(password: str) -> str:
    """Hash with the stdlib scrypt KDF; the encoded value contains its salt and parameters."""
    salt = os.urandom(16)
    key = hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1, dklen=32)
    enc = base64.urlsafe_b64encode
    return f"scrypt$16384$8$1${enc(salt).decode()}${enc(key).decode()}"


def verify_password(password: str, encoded: str) -> bool:
    try:
        algorithm, n, r, p, salt_text, key_text = encoded.split("$", 5)
        if algorithm != "scrypt":
            return False
        salt = base64.urlsafe_b64decode(salt_text.encode())
        expected = base64.urlsafe_b64decode(key_text.encode())
        actual = hashlib.scrypt(password.encode(), salt=salt, n=int(n), r=int(r), p=int(p), dklen=len(expected))
        return hmac.compare_digest(actual, expected)
    except (ValueError, TypeError):
        return False


def create_one_time_token() -> tuple[str, str]:
    raw = secrets.token_urlsafe(32)
    return raw, hashlib.sha256(raw.encode()).hexdigest()


def hash_one_time_token(raw: str) -> str:
    return hashlib.sha256(raw.encode()).hexdigest()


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
