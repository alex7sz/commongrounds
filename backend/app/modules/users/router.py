from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core import auth
from app.core.db import get_session
from app.modules.users.models import User
from app.modules.users.schemas import AppleLoginIn, TokenOut, UserOut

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
    return TokenOut(access_token=auth.create_access_token(user.id), user_id=user.id)


@router.get("/me", response_model=UserOut)
def me(user: User = Depends(auth.current_user)) -> User:
    return user
