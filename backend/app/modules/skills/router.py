from fastapi import APIRouter, Depends

from app.core.auth import current_user
from app.modules.users.models import User

router = APIRouter(prefix="/skills")


@router.get("/")
def list_skills(user: User = Depends(current_user)) -> list:
    return []
