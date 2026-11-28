import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    database_url: str
    jwt_secret: str
    apple_bundle_id: str
    # POST /auth/dev logs in without Apple. Local development and tests only, never in the cloud.
    dev_login: bool
    # APNs (push notifications). All optional: without a key, pushes are silently skipped.
    apns_key: str | None  # contents of the .p8 key (\n escapes allowed)
    apns_key_id: str | None
    apns_team_id: str | None
    apns_sandbox: bool  # true for builds run from Xcode, false for TestFlight/App Store


def _load() -> Settings:
    return Settings(
        database_url=os.environ["DATABASE_URL"],
        jwt_secret=os.environ["JWT_SECRET"],
        apple_bundle_id=os.environ["APPLE_BUNDLE_ID"],
        dev_login=os.environ.get("DEV_LOGIN") == "1",
        apns_key=(os.environ.get("APNS_KEY") or "").replace("\\n", "\n") or None,
        apns_key_id=os.environ.get("APNS_KEY_ID") or None,
        apns_team_id=os.environ.get("APNS_TEAM_ID") or None,
        apns_sandbox=os.environ.get("APNS_SANDBOX") == "1",
    )


settings = _load()
