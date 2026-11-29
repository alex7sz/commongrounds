from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.db import get_session
from app.modules.events.router import ACTIVE_REMINDER, select_events
from app.modules.events.schemas import EventOut
from app.modules.users.models import User

# The newsfeed is not its own table: it is the events that their organizer posted after they took place,
# plus planned events whose organizer is still calling for people (an active reminder).
router = APIRouter()


@router.get("/news", response_model=list[EventOut])
def newsfeed(user: User = Depends(current_user), session: Session = Depends(get_session)) -> list[dict]:
    """Posted events and active "needs people" reminders in the caller's communities, newest first.

    A reminder card has `posted_at = null` and `reminder_at` set.
    """
    return select_events(
        session,
        user.id,
        f"(e.posted_at IS NOT NULL OR {ACTIVE_REMINDER}) "
        "AND e.community_id IN (SELECT community_id FROM memberships WHERE user_id = :me)",
        {},
        order="coalesce(e.posted_at, e.reminder_at) DESC, e.id",
    )
