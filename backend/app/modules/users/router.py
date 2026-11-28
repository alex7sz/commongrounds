from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core import auth
from app.core.config import settings
from app.core.db import get_session
from app.modules.users.models import User
from app.modules.users.schemas import AppleLoginIn, DevLoginIn, TokenOut, UserOut

router = APIRouter()


@router.post("/auth/apple", response_model=TokenOut)
def login_with_apple(body: AppleLoginIn, session: Session = Depends(get_session)) -> TokenOut:
    claims = auth.verify_apple_token(body.identity_token)
    user = session.scalar(select(User).where(User.apple_sub == claims.sub))
    if user is None:
        user = User(apple_sub=claims.sub, name=body.name)
        session.add(user)
        session.commit()
        session.refresh(user)
    elif body.name and not user.name:
        # Apple sends the name only on the first authorization; keep it if an earlier login came without one.
        user.name = body.name
        session.commit()
    return TokenOut(access_token=auth.create_access_token(user.id), user_id=user.id)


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


@router.get("/me", response_model=UserOut)
def me(user: User = Depends(auth.current_user)) -> User:
    return user
