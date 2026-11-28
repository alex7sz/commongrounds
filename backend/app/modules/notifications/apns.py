"""Apple Push Notification service: token-based auth (.p8 key) over HTTP/2.

Sending is best effort and never raises into a request: no key configured means no pushes.
"""
import logging
import time
import uuid

import httpx
import jwt
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.db import SessionLocal

log = logging.getLogger(__name__)

_PRODUCTION = "https://api.push.apple.com"
_SANDBOX = "https://api.sandbox.push.apple.com"
_TOKEN_TTL_S = 40 * 60  # Apple requires a refresh between 20 and 60 minutes
# APNs says a token is dead with 410, or 400 + one of these reasons.
_DEAD_REASONS = {"BadDeviceToken", "Unregistered", "DeviceTokenNotForTopic"}

_cached: tuple[str, float] | None = None


def enabled() -> bool:
    return bool(settings.apns_key and settings.apns_key_id and settings.apns_team_id)


def _provider_token() -> str:
    global _cached
    if _cached and time.time() - _cached[1] < _TOKEN_TTL_S:
        return _cached[0]
    now = time.time()
    token = jwt.encode(
        {"iss": settings.apns_team_id, "iat": int(now)},
        settings.apns_key,
        algorithm="ES256",
        headers={"kid": settings.apns_key_id},
    )
    _cached = (token, now)
    return token


def tokens_for_users(session: Session, user_ids: list[uuid.UUID]) -> list[str]:
    if not enabled() or not user_ids:
        return []
    rows = session.execute(
        text("SELECT DISTINCT token FROM device_tokens WHERE user_id = ANY(CAST(:ids AS uuid[]))"),
        {"ids": [str(i) for i in user_ids]},
    )
    return [r[0] for r in rows]


def _forget(tokens: list[str]) -> None:
    with SessionLocal() as session:
        session.execute(text("DELETE FROM device_tokens WHERE token = ANY(:t)"), {"t": tokens})
        session.commit()


def send_chat_message(tokens: list[str], title: str, body: str, chat_id: uuid.UUID) -> None:
    """Background task: one alert push per device token; dead tokens are removed."""
    if not tokens or not enabled():
        return
    payload = {
        "aps": {"alert": {"title": title, "body": body}, "sound": "default", "thread-id": str(chat_id)},
        "chat_id": str(chat_id),
    }
    headers = {
        "authorization": f"bearer {_provider_token()}",
        "apns-topic": settings.apple_bundle_id,
        "apns-push-type": "alert",
        "apns-priority": "10",
    }
    base = _SANDBOX if settings.apns_sandbox else _PRODUCTION
    dead: list[str] = []
    try:
        with httpx.Client(http2=True, timeout=10) as client:
            for token in tokens:
                resp = client.post(f"{base}/3/device/{token}", json=payload, headers=headers)
                if resp.status_code == 200:
                    continue
                reason = resp.json().get("reason", "") if resp.content else ""
                if resp.status_code == 410 or reason in _DEAD_REASONS:
                    dead.append(token)
                else:
                    log.warning("APNs rejected a push: %s %s", resp.status_code, reason)
        if dead:
            _forget(dead)
    except Exception:  # noqa: BLE001 - a failed push must never break chat
        log.exception("APNs push failed")
