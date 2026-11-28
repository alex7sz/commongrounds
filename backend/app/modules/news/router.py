from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.db import get_session
from app.modules.events.router import select_events
from app.modules.events.schemas import EventOut
from app.modules.users.models import User

# The newsfeed is not its own table: it is the events that their organizer posted after they took place.
router = APIRouter()


@router.get("/news", response_model=list[EventOut])
def newsfeed(user: User = Depends(current_user), session: Session = Depends(get_session)) -> list[dict]:
    """Posted events in the caller's communities, newest post first."""
    return select_events(
        session,
        user.id,
        "e.posted_at IS NOT NULL "
        "AND e.community_id IN (SELECT community_id FROM memberships WHERE user_id = :me)",
        {},
        order="e.posted_at DESC, e.id",
    )
