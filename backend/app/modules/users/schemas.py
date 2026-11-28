import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict


class AppleLoginIn(BaseModel):
    identity_token: str
    name: str | None = None


class TokenOut(BaseModel):
    access_token: str
    user_id: uuid.UUID


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str | None
    created_at: datetime
