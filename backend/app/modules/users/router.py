import hmac
import logging
import secrets
import smtplib
import uuid
from datetime import UTC, datetime, timedelta
from email.message import EmailMessage
from urllib.parse import urlparse

from fastapi import APIRouter, Depends, HTTPException, Header, Request, Response, UploadFile
from fastapi.responses import HTMLResponse
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core import auth
from app.core.config import settings
from app.core.db import get_session
from app.core.storage import get_storage, photo_url
from app.modules.users import charity_trust as trust
from app.modules.users.models import AuthToken, Charity, CharityReport, User
from app.modules.users.schemas import (
    AppleLoginIn, AuthActionOut, CharityOut, CharityRegisterIn, CharityReviewOut,
    DevLoginIn, EmailLoginIn, ReportIn, EmailRegisterIn, PasswordResetConfirmIn, PasswordResetRequestIn, TokenIn,
    RegisterOut, TokenOut, UserOut,
)

router = APIRouter()


def _email(value: str) -> str:
    value = value.strip().lower()
    if "@" not in value or value.startswith("@") or value.endswith("@"):
        raise HTTPException(status_code=422, detail="Enter a valid email address")
    return value


def _url(value: str, field: str) -> str:
    parsed = urlparse(value.strip())
    if parsed.scheme not in {"http", "https"} or not parsed.netloc:
        raise HTTPException(status_code=422, detail=f"{field} must be an http(s) URL")
    return value.strip()


_FREE_MAIL = {"gmail.com", "googlemail.com", "outlook.com", "hotmail.com", "live.com", "yahoo.com", "icloud.com",
              "me.com", "gmx.de", "gmx.net", "web.de", "t-online.de", "o2mail.de", "proton.me", "protonmail.com"}
REPORTS_TO_SUSPEND = 3


def _domain_matches(email: str, website_url: str) -> bool:
    """True when the email lives on the charity's own website domain."""
    mail = email.rsplit("@", 1)[-1].lower()
    return bool(mail) and mail not in _FREE_MAIL and "." in mail and trust.same_site(mail, trust.host_of(website_url))


def _maybe_verify(charity: Charity, user: User) -> bool:
    """Verified badge needs ALL of: confirmed email on the charity's domain, and proof the site is theirs."""
    if charity.verification_status == "pending" and charity.email_confirmed_at and charity.website_proven_at \
            and user.email and _domain_matches(user.email, charity.website_url):
        charity.verification_status = "verified"
        charity.verified_at = datetime.now(UTC)
        return True
    return False


def _email_user(session: Session, email: str) -> User | None:
    return session.scalar(select(User).where(User.email == email))


def _token(user: User) -> TokenOut:
    return TokenOut(access_token=auth.create_access_token(user.id), user_id=user.id)


def _issue_auth_token(session: Session, user: User, kind: str, hours: int) -> str:
    raw, token_hash = auth.create_one_time_token()
    session.add(AuthToken(user_id=user.id, kind=kind, token_hash=token_hash,
                          expires_at=datetime.now(UTC).replace(microsecond=0) + timedelta(hours=hours)))
    return raw


def _confirm_link(request: Request, raw: str) -> str:
    base = settings.public_base_url or str(request.base_url).rstrip("/")
    return f"{base}/auth/email/confirm?token={raw}"


def _verification_mail(request: Request, raw: str, what: str) -> str:
    return (f"Welcome to Common Grounds!\n\nConfirm your email for your {what} by opening this link:\n\n"
            f"{_confirm_link(request, raw)}\n\nThe link works for 24 hours. If you did not sign up, ignore this email.\n")


def _register_out(user: User) -> RegisterOut:
    if not user.email_verified:
        return RegisterOut(verification_required=True)
    token = _token(user)
    return RegisterOut(access_token=token.access_token, user_id=token.user_id)


def _verification_required() -> bool:
    return bool(settings.smtp_host and settings.require_email_verification)


def _send_auth_email(recipient: str, subject: str, body: str, debug_token: str | None) -> None:
    if not settings.smtp_host:
        if settings.dev_login:
            # Local testing without SMTP: the code is readable in `docker compose logs backend`.
            logging.getLogger("uvicorn.error").warning("DEV EMAIL to %s | %s | code: %s", recipient, subject, debug_token)
            return
        raise HTTPException(status_code=503, detail="Email delivery is not configured")
    message = EmailMessage()
    message["From"] = settings.email_from
    message["To"] = recipient
    message["Subject"] = subject
    message.set_content(body)
    with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as smtp:
        smtp.starttls()
        if settings.smtp_username and settings.smtp_password:
            smtp.login(settings.smtp_username, settings.smtp_password)
        smtp.send_message(message)


def _consume_token(session: Session, raw: str, kind: str) -> tuple[AuthToken, User]:
    token = session.scalar(select(AuthToken).where(
        AuthToken.token_hash == auth.hash_one_time_token(raw), AuthToken.kind == kind,
        AuthToken.used_at.is_(None), AuthToken.expires_at > datetime.now(UTC),
    ))
    if token is None:
        raise HTTPException(status_code=400, detail="This token is invalid or expired")
    user = session.get(User, token.user_id)
    if user is None:
        raise HTTPException(status_code=400, detail="This token is invalid")
    token.used_at = datetime.now(UTC)
    return token, user


@router.post("/auth/apple", response_model=TokenOut)
def login_with_apple(body: AppleLoginIn, session: Session = Depends(get_session)) -> TokenOut:
    claims = auth.verify_apple_token(body.identity_token)
    user = session.scalar(select(User).where(User.apple_sub == claims.sub))
    if user is None:
        # Apple accounts stay separate from email accounts; do not use Apple's optional email
        # claim as a linking key.
        user = User(apple_sub=claims.sub, name=body.name)
        session.add(user)
        session.commit()
        session.refresh(user)
    elif body.name and not user.name:
        # Apple sends the name only on the first authorization; keep it if an earlier login came without one.
        user.name = body.name
        session.commit()
    return TokenOut(access_token=auth.create_access_token(user.id), user_id=user.id)


@router.post("/auth/email/register", response_model=RegisterOut)
def register_email(body: EmailRegisterIn, request: Request, session: Session = Depends(get_session)) -> RegisterOut:
    email = _email(body.email)
    if _email_user(session, email):
        raise HTTPException(status_code=409, detail="An account with this email already exists")
    # Confirmation by email only when an email server is configured and REQUIRE_EMAIL_VERIFICATION=1.
    user = User(email=email, password_hash=auth.hash_password(body.password), name=body.name.strip(),
                email_verified=settings.dev_login or not _verification_required())
    session.add(user)
    session.flush()
    if not user.email_verified:
        raw = _issue_auth_token(session, user, "email_verification", 24)
        _send_auth_email(email, "Confirm your Common Grounds email", _verification_mail(request, raw, "account"), raw)
    session.commit()
    session.refresh(user)
    return _register_out(user)


@router.post("/auth/email/login", response_model=TokenOut, dependencies=[Depends(trust.rate_limit(20))])
def login_email(body: EmailLoginIn, session: Session = Depends(get_session)) -> TokenOut:
    user = _email_user(session, _email(body.email))
    if user is None or not user.password_hash or not auth.verify_password(body.password, user.password_hash):
        raise HTTPException(status_code=401, detail="Incorrect email or password")
    if not user.email_verified:
        raise HTTPException(status_code=403, detail="Verify your email before logging in")
    return _token(user)


@router.post("/auth/charity/register", response_model=RegisterOut, dependencies=[Depends(trust.rate_limit(10))])
def register_charity(body: CharityRegisterIn, request: Request, session: Session = Depends(get_session)) -> RegisterOut:
    email = _email(body.email)
    if _email_user(session, email):
        raise HTTPException(status_code=409, detail="An account with this email already exists")
    website_url, donation_url = _url(body.website_url, "Website URL"), _url(body.donation_url, "Donation URL")
    host, key = trust.host_of(website_url), trust.name_key(body.legal_name)
    if not trust.donation_host_ok(trust.host_of(donation_url), host):
        raise HTTPException(status_code=422, detail="The donation page must be on your website's domain or a known donation platform (PayPal, Betterplace, GoFundMe)")
    for other_host, other_key in session.execute(select(Charity.website_host, Charity.name_key)
                                                  .where(Charity.verification_status != "rejected")):
        if (other_host, other_key) and (other_host == host or other_key == key):
            raise HTTPException(status_code=409, detail="A charity with this name or website is already registered")
        if trust.looks_like(other_host, other_key, host, key):
            raise HTTPException(status_code=409, detail="This name or website is too similar to an existing charity")
    demo_verified = settings.dev_login and (body.demo_verify or (settings.charity_demo_code and body.demo_code == settings.charity_demo_code))
    user = User(email=email, password_hash=auth.hash_password(body.password), name=body.name.strip(), account_type="charity",
                email_verified=settings.dev_login or not _verification_required())
    session.add(user)
    session.flush()
    session.add(Charity(
        user_id=user.id,
        legal_name=body.legal_name.strip(),
        website_url=website_url, donation_url=donation_url, city=body.city.strip(),
        website_host=host, name_key=key, proof_token=secrets.token_hex(16),
        verification_status="verified" if demo_verified else "pending",
        verified_at=datetime.now(UTC) if demo_verified else None,
        email_confirmed_at=datetime.now(UTC) if not _verification_required() else None,
    ))
    if not user.email_verified:
        raw = _issue_auth_token(session, user, "email_verification", 24)
        _send_auth_email(email, "Confirm your Common Grounds charity email", _verification_mail(request, raw, "charity account"), raw)
    session.commit()
    session.refresh(user)
    return _register_out(user)


@router.post("/auth/email/verify", response_model=AuthActionOut, dependencies=[Depends(trust.rate_limit(10))])
def verify_email(body: TokenIn, session: Session = Depends(get_session)) -> AuthActionOut:
    _, user = _consume_token(session, body.token, "email_verification")
    user.email_verified = True
    message = "Email verified. You can now log in."
    charity = session.scalar(select(Charity).where(Charity.user_id == user.id)) if user.account_type == "charity" else None
    if charity:
        charity.email_confirmed_at = datetime.now(UTC)
        if _maybe_verify(charity, user):
            message = "Email verified, and your charity is verified."
        elif charity.verification_status == "pending":
            message = "Email verified. To get the verified badge, prove your website is yours (see your profile)."
    session.commit()
    return AuthActionOut(message=message)


_CONFIRM_PAGE = """<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Common Grounds</title><style>body{font-family:-apple-system,system-ui,sans-serif;max-width:420px;margin:12vh auto;padding:0 20px;text-align:center;color:#222}
button{background:#1B8A5A;color:#fff;border:0;border-radius:12px;padding:14px 22px;font-size:17px;font-weight:600}p{line-height:1.5}</style></head>
<body><h1>Common Grounds</h1><p id="msg">Tap the button to confirm your email.</p><button id="go">Confirm email</button>
<script>const t=new URLSearchParams(location.search).get("token")||"";
document.getElementById("go").onclick=async()=>{const b=document.getElementById("go"),m=document.getElementById("msg");b.disabled=true;
try{const r=await fetch("/auth/email/verify",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({token:t})});
const j=await r.json();m.textContent=r.ok?j.message+" Go back to the app and log in.":(j.detail||"This link is invalid or expired.");if(r.ok)b.remove();else b.disabled=false;}
catch(e){m.textContent="Something went wrong. Try again.";b.disabled=false;}};</script></body></html>"""


@router.get("/auth/email/confirm", response_class=HTMLResponse, include_in_schema=False)
def confirm_email_page() -> HTMLResponse:
    # A button, not an automatic confirmation: mail scanners that open links must not use up the token.
    return HTMLResponse(_CONFIRM_PAGE)


@router.post("/auth/password-reset/request", response_model=AuthActionOut)
def request_password_reset(body: PasswordResetRequestIn, session: Session = Depends(get_session)) -> AuthActionOut:
    user = _email_user(session, _email(body.email))
    debug_token = None
    if user and user.password_hash:
        raw = _issue_auth_token(session, user, "password_reset", 1)
        debug_token = raw if settings.dev_login else None
        _send_auth_email(body.email, "Reset your Common Ground password",
                         f"Use this password reset token in Common Ground:\n\n{raw}\n", raw)
        session.commit()
    return AuthActionOut(message="If an account exists, reset instructions have been sent.", debug_token=debug_token)


@router.post("/auth/password-reset/confirm", response_model=AuthActionOut)
def confirm_password_reset(body: PasswordResetConfirmIn, session: Session = Depends(get_session)) -> AuthActionOut:
    _, user = _consume_token(session, body.token, "password_reset")
    user.password_hash = auth.hash_password(body.new_password)
    user.email_verified = True
    session.commit()
    return AuthActionOut(message="Password changed. You can now log in.")


@router.post("/auth/dev", response_model=TokenOut)
def dev_login(body: DevLoginIn, session: Session = Depends(get_session)) -> TokenOut:
    """Logs in as a dev user by name, without Apple. Only when DEV_LOGIN=1 (local stack, tests, smoke test)."""
    if not settings.dev_login:
        raise HTTPException(status_code=404, detail="Not Found")
    apple_sub = f"dev:{body.name.strip().lower()}"
    user = session.scalar(select(User).where(User.apple_sub == apple_sub))
    if user is None:
        user = User(apple_sub=apple_sub, name=body.name.strip())
        session.add(user)
        session.commit()
        session.refresh(user)
    return TokenOut(access_token=auth.create_access_token(user.id), user_id=user.id)


def _user_out(user: User) -> dict:
    return {"id": user.id, "name": user.name, "email": user.email, "account_type": user.account_type,
            "photo_url": photo_url(user.photo_key) if user.photo_key else None, "created_at": user.created_at}


@router.get("/me", response_model=UserOut)
def me(user: User = Depends(auth.current_user)) -> dict:
    return _user_out(user)


MAX_PROFILE_PHOTO_BYTES = 5 * 1024 * 1024


@router.put("/me/photo", response_model=UserOut)
async def set_my_photo(file: UploadFile, user: User = Depends(auth.current_user),
                       session: Session = Depends(get_session)) -> dict:
    """Sets (or replaces) my profile photo. JPEG/PNG/HEIC by magic bytes, at most 5 MB."""
    from app.modules.photos.router import detect_type  # local import: photos.router imports this module's User

    data = await file.read(MAX_PROFILE_PHOTO_BYTES + 1)
    if len(data) > MAX_PROFILE_PHOTO_BYTES:
        raise HTTPException(status_code=413, detail="Photos can be at most 5 MB")
    detected = detect_type(data[:16])
    if detected is None:
        raise HTTPException(status_code=415, detail="Only JPEG, PNG or HEIC photos")
    content_type, extension = detected
    key = f"users/{user.id}/{uuid.uuid4()}.{extension}"
    old = user.photo_key
    get_storage().save(key, data, content_type)
    user.photo_key = key
    session.commit()
    if old:
        get_storage().delete(old)
    return _user_out(user)


@router.delete("/me/photo", status_code=204)
def delete_my_photo(user: User = Depends(auth.current_user), session: Session = Depends(get_session)) -> Response:
    old = user.photo_key
    user.photo_key = None
    session.commit()
    if old:
        get_storage().delete(old)
    return Response(status_code=204)


@router.get("/me/charity", response_model=CharityOut)
def my_charity(user: User = Depends(auth.current_user), session: Session = Depends(get_session)) -> Charity:
    charity = session.scalar(select(Charity).where(Charity.user_id == user.id))
    if charity is None:
        raise HTTPException(status_code=404, detail="This account is not a charity")
    return charity


@router.post("/me/charity/check-website", response_model=CharityOut, dependencies=[Depends(trust.rate_limit(6))])
def check_website(user: User = Depends(auth.current_user), session: Session = Depends(get_session)) -> Charity:
    charity = session.scalar(select(Charity).where(Charity.user_id == user.id))
    if charity is None:
        raise HTTPException(status_code=404, detail="This account is not a charity")
    if charity.proof_token not in trust.fetch_proof(charity.website_host):
        raise HTTPException(status_code=422, detail=f"We could not find your code at https://{charity.website_host}{trust.PROOF_PATH}")
    charity.website_proven_at = datetime.now(UTC)
    _maybe_verify(charity, user)
    session.commit()
    session.refresh(charity)
    return charity


@router.post("/charities/{charity_id}/report", response_model=AuthActionOut, dependencies=[Depends(trust.rate_limit(10))])
def report_charity(charity_id: uuid.UUID, body: ReportIn, user: User = Depends(auth.current_user),
                   session: Session = Depends(get_session)) -> AuthActionOut:
    charity = session.get(Charity, charity_id)
    if charity is None:
        raise HTTPException(status_code=404, detail="Charity not found")
    if charity.user_id == user.id:
        raise HTTPException(status_code=422, detail="You cannot report your own charity")
    if session.scalar(select(CharityReport.id).where(CharityReport.charity_id == charity.id, CharityReport.reporter_id == user.id)):
        return AuthActionOut(message="You already reported this charity.")
    session.add(CharityReport(charity_id=charity.id, reporter_id=user.id, reason=body.reason.strip()))
    session.flush()
    count = session.scalar(select(func.count()).select_from(CharityReport).where(CharityReport.charity_id == charity.id))
    if count >= REPORTS_TO_SUSPEND and charity.verification_status in {"pending", "verified"}:
        charity.verification_status = "suspended"
    session.commit()
    return AuthActionOut(message="Thanks. Enough reports hide the badge until it is re-checked.")


@router.post("/charities/{charity_id}/verify", response_model=CharityOut)
def verify_charity(
    charity_id: uuid.UUID,
    x_admin_token: str | None = Header(default=None),
    session: Session = Depends(get_session),
) -> Charity:
    if not settings.charity_admin_token or not hmac.compare_digest(x_admin_token or "", settings.charity_admin_token):
        raise HTTPException(status_code=404, detail="Not Found")
    charity = session.get(Charity, charity_id)
    if charity is None:
        raise HTTPException(status_code=404, detail="Charity not found")
    charity.verification_status = "verified"
    charity.verified_at = datetime.now(UTC)
    session.commit()
    session.refresh(charity)
    return charity


@router.get("/admin/charities/pending", response_model=list[CharityReviewOut])
def pending_charities(
    x_admin_token: str | None = Header(default=None),
    session: Session = Depends(get_session),
) -> list[CharityReviewOut]:
    if not settings.charity_admin_token or not hmac.compare_digest(x_admin_token or "", settings.charity_admin_token):
        raise HTTPException(status_code=404, detail="Not Found")
    rows = session.execute(
        select(Charity, User.email, User.name)
        .join(User, User.id == Charity.user_id)
        .where(Charity.verification_status == "pending")
        .order_by(Charity.created_at)
    )
    return [CharityReviewOut.model_validate({**charity.__dict__, "email": email, "contact_name": name})
            for charity, email, name in rows]


@router.post("/charities/{charity_id}/reject", response_model=CharityOut)
def reject_charity(
    charity_id: uuid.UUID,
    x_admin_token: str | None = Header(default=None),
    session: Session = Depends(get_session),
) -> Charity:
    if not settings.charity_admin_token or not hmac.compare_digest(x_admin_token or "", settings.charity_admin_token):
        raise HTTPException(status_code=404, detail="Not Found")
    charity = session.get(Charity, charity_id)
    if charity is None:
        raise HTTPException(status_code=404, detail="Charity not found")
    charity.verification_status = "rejected"
    charity.verified_at = None
    session.commit()
    session.refresh(charity)
    return charity
