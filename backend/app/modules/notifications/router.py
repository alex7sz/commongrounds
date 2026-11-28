from fastapi import APIRouter, Depends, Response
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.db import get_session
from app.modules.users.models import User

router = APIRouter(prefix="/notifications")


class DeviceTokenBody(BaseModel):
    token: str = Field(min_length=16, max_length=512)
    platform: str = Field(default="ios", pattern="^ios$")


@router.post("/device-token", status_code=204)
def register_device_token(body: DeviceTokenBody, user: User = Depends(current_user), session: Session = Depends(get_session)) -> Response:
    # A device token belongs to one phone: whoever logged in last owns it.
    session.execute(text("DELETE FROM device_tokens WHERE token = :token AND user_id <> :user"), {"user": user.id, "token": body.token})
    session.execute(text("""
        INSERT INTO device_tokens (user_id, token, platform)
        VALUES (:user, :token, :platform)
        ON CONFLICT (user_id, token) DO UPDATE SET created_at = clock_timestamp()
    """), {"user": user.id, "token": body.token, "platform": body.platform})
    session.commit()
    return Response(status_code=204)


@router.delete("/device-token", status_code=204)
def unregister_device_token(body: DeviceTokenBody, user: User = Depends(current_user), session: Session = Depends(get_session)) -> Response:
    session.execute(text("DELETE FROM device_tokens WHERE user_id = :user AND token = :token"), {"user": user.id, "token": body.token})
    session.commit()
    return Response(status_code=204)
