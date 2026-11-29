import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field


class AppleLoginIn(BaseModel):
    identity_token: str
    name: str | None = None


class EmailLoginIn(BaseModel):
    email: str = Field(min_length=3, max_length=320)
    password: str = Field(min_length=8, max_length=200)


class TokenIn(BaseModel):
    token: str = Field(min_length=20, max_length=200)


class PasswordResetRequestIn(BaseModel):
    email: str = Field(min_length=3, max_length=320)


class PasswordResetConfirmIn(TokenIn):
    new_password: str = Field(min_length=8, max_length=200)


class AuthActionOut(BaseModel):
    message: str
    debug_token: str | None = None


class EmailRegisterIn(EmailLoginIn):
    name: str = Field(min_length=1, max_length=100)


class CharityRegisterIn(EmailRegisterIn):
    legal_name: str = Field(min_length=2, max_length=200)
    website_url: str = Field(min_length=8, max_length=500)
    donation_url: str = Field(min_length=8, max_length=500)
    city: str = Field(min_length=2, max_length=100)
    demo_code: str | None = Field(default=None, max_length=100)
    # Local testing only: skips the review. Ignored unless the backend runs with DEV_LOGIN=1.
    demo_verify: bool = False


class DevLoginIn(BaseModel):
    name: str = Field(min_length=1, max_length=100)


class TokenOut(BaseModel):
    access_token: str
    user_id: uuid.UUID


class RegisterOut(BaseModel):
    # Either a session, or verification_required: the account exists but must be confirmed by email before login.
    access_token: str | None = None
    user_id: uuid.UUID | None = None
    verification_required: bool = False


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str | None
    email: str | None
    account_type: str
    photo_url: str | None = None
    created_at: datetime


class ReportIn(BaseModel):
    reason: str = Field(min_length=3, max_length=500)


class CharityOut(BaseModel):
    id: uuid.UUID
    legal_name: str
    website_url: str
    donation_url: str
    city: str
    verification_status: str
    verified_at: datetime | None
    website_host: str
    proof_token: str | None = None
    email_confirmed: bool = False
    website_proven: bool = False


class CharityReviewOut(CharityOut):
    email: str | None
    contact_name: str | None
