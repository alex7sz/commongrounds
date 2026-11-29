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
    # Photo files: "local" (a folder served at /media, development and tests) or "gcs" (Cloud Storage bucket).
    photo_storage: str
    photo_bucket: str | None
    media_dir: str
    # Start of every photo URL the API returns: the bucket's public URL, or this backend's /media for local.
    photo_base_url: str
    charity_demo_code: str | None
    charity_admin_token: str | None
    smtp_host: str | None
    smtp_port: int
    smtp_username: str | None
    smtp_password: str | None
    email_from: str
    # Signup needs an email confirmation only when this is on AND smtp_host is set. Off by default: the app has no
    # screen for the token yet, so a confirmation would lock users out after they log out.
    require_email_verification: bool
    # Public URL of this API, used for the confirmation link in emails (falls back to the request's own URL).
    public_base_url: str | None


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
        photo_storage=os.environ.get("PHOTO_STORAGE", "local"),
        photo_bucket=os.environ.get("PHOTO_BUCKET") or None,
        media_dir=os.environ.get("MEDIA_DIR", "media"),
        photo_base_url=(
            os.environ.get("PHOTO_BASE_URL")
            or (f"https://storage.googleapis.com/{os.environ['PHOTO_BUCKET']}"
                if os.environ.get("PHOTO_STORAGE") == "gcs" and os.environ.get("PHOTO_BUCKET")
                else "http://localhost:8000/media")
        ).rstrip("/"),
        charity_demo_code=os.environ.get("CHARITY_DEMO_CODE"),
        charity_admin_token=os.environ.get("CHARITY_ADMIN_TOKEN"),
        smtp_host=os.environ.get("SMTP_HOST"),
        smtp_port=int(os.environ.get("SMTP_PORT", "587")),
        smtp_username=os.environ.get("SMTP_USERNAME"),
        smtp_password=os.environ.get("SMTP_PASSWORD"),
        email_from=os.environ.get("EMAIL_FROM", "Common Ground <noreply@example.com>"),
        require_email_verification=os.environ.get("REQUIRE_EMAIL_VERIFICATION") == "1",
        public_base_url=(os.environ.get("PUBLIC_BASE_URL") or "").rstrip("/") or None,
    )


settings = _load()
