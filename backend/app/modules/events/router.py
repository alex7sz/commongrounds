import uuid

from fastapi import APIRouter, Depends, HTTPException, Response
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.db import get_session
from app.modules.events.schemas import EventCreate, EventOut, EventStatusUpdate
from app.modules.users.models import User

router = APIRouter()

_COLUMNS = """
    e.id, e.community_id, e.name, e.description, e.starts_at, e.type, e.status, e.created_at,
    ST_Y(e.location::geometry) AS lat, ST_X(e.location::geometry) AS lon,
    (SELECT count(*) FROM event_participants p WHERE p.event_id = e.id) AS participant_count
"""


def _community_exists(session: Session, community_id: uuid.UUID) -> bool:
    return (
        session.execute(
            text("SELECT 1 FROM communities WHERE id = :id"), {"id": community_id}
        ).first()
        is not None
    )


def _is_member(session: Session, community_id: uuid.UUID, user_id: uuid.UUID) -> bool:
    return (
        session.execute(
            text("SELECT 1 FROM memberships WHERE community_id = :c AND user_id = :u"),
            {"c": community_id, "u": user_id},
        ).first()
        is not None
    )


def _get_event_or_404(session: Session, event_id: uuid.UUID) -> dict:
    row = session.execute(
        text(f"SELECT {_COLUMNS} FROM events e WHERE e.id = :id"), {"id": event_id}
    ).mappings().first()
    if row is None:
        raise HTTPException(status_code=404, detail="Event not found")
    return dict(row)


@router.post("/communities/{community_id}/events", response_model=EventOut, status_code=201)
def create_event(
    community_id: uuid.UUID,
    body: EventCreate,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    if not _community_exists(session, community_id):
        raise HTTPException(status_code=404, detail="Community not found")
    if not _is_member(session, community_id, user.id):
        raise HTTPException(status_code=403, detail="Not a member of this community")
    event_id = session.execute(
        text(
            """
            INSERT INTO events (community_id, name, description, starts_at, location, type,
                                created_by)
            VALUES (:community_id, :name, :description, :starts_at,
                    CASE WHEN CAST(:lat AS float8) IS NULL THEN NULL
                         ELSE ST_SetSRID(ST_MakePoint(CAST(:lon AS float8),
                                                      CAST(:lat AS float8)), 4326)::geography
                    END,
                    :type, :user_id)
            RETURNING id
            """
        ),
        {**body.model_dump(), "community_id": community_id, "user_id": user.id},
    ).scalar_one()
    session.execute(
        text("INSERT INTO event_participants (event_id, user_id, role) VALUES (:e, :u, 'organizer')"),
        {"e": event_id, "u": user.id},
    )
    result = _get_event_or_404(session, event_id)
    session.commit()
    return result


@router.get("/communities/{community_id}/events", response_model=list[EventOut])
def list_events(
    community_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> list[dict]:
    if not _community_exists(session, community_id):
        raise HTTPException(status_code=404, detail="Community not found")
    rows = session.execute(
        text(
            f"""
            SELECT {_COLUMNS} FROM events e
            WHERE e.community_id = :c
            ORDER BY e.starts_at ASC NULLS LAST, e.created_at, e.id
            """
        ),
        {"c": community_id},
    ).mappings()
    return [dict(r) for r in rows]


@router.post("/events/{event_id}/join", status_code=204)
def join_event(
    event_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    event = _get_event_or_404(session, event_id)
    if not _is_member(session, event["community_id"], user.id):
        raise HTTPException(status_code=403, detail="Not a member of this community")
    session.execute(
        text(
            "INSERT INTO event_participants (event_id, user_id, role) "
            "VALUES (:e, :u, 'participant') ON CONFLICT DO NOTHING"
        ),
        {"e": event_id, "u": user.id},
    )
    session.commit()
    return Response(status_code=204)


@router.post("/events/{event_id}/leave", status_code=204)
def leave_event(
    event_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    _get_event_or_404(session, event_id)
    deleted = session.execute(
        text(
            "DELETE FROM event_participants "
            "WHERE event_id = :e AND user_id = :u AND role <> 'organizer'"
        ),
        {"e": event_id, "u": user.id},
    )
    if deleted.rowcount == 0:
        is_organizer = session.execute(
            text(
                "SELECT 1 FROM event_participants "
                "WHERE event_id = :e AND user_id = :u AND role = 'organizer'"
            ),
            {"e": event_id, "u": user.id},
        ).first()
        if is_organizer is not None:
            raise HTTPException(status_code=409, detail="The organizer cannot leave the event")
    session.commit()
    return Response(status_code=204)


@router.patch("/events/{event_id}/status", response_model=EventOut)
def update_event_status(
    event_id: uuid.UUID,
    body: EventStatusUpdate,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    _get_event_or_404(session, event_id)
    is_organizer = session.execute(
        text(
            "SELECT 1 FROM event_participants "
            "WHERE event_id = :e AND user_id = :u AND role = 'organizer'"
        ),
        {"e": event_id, "u": user.id},
    ).first()
    if is_organizer is None:
        raise HTTPException(status_code=403, detail="Only the organizer can change the status")
    session.execute(
        text("UPDATE events SET status = :s WHERE id = :e"), {"s": body.status, "e": event_id}
    )
    result = _get_event_or_404(session, event_id)
    session.commit()
    return result
