import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    database_url: str
    jwt_secret: str
    apple_bundle_id: str
    # POST /auth/dev logs in without Apple. Local development and tests only, never in the cloud.
    dev_login: bool


def _load() -> Settings:
    return Settings(
        database_url=os.environ["DATABASE_URL"],
        jwt_secret=os.environ["JWT_SECRET"],
        apple_bundle_id=os.environ["APPLE_BUNDLE_ID"],
        dev_login=os.environ.get("DEV_LOGIN") == "1",
    )


settings = _load()
