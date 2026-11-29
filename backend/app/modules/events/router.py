import uuid
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.db import get_session
from app.modules.events.schemas import (
    EVENT_STATUSES,
    NEED_OFFER_STATUSES,
    EventCreate,
    EventOut,
    EventPost,
    EventStatusUpdate,
    EventUpdate,
    Kind,
    Reaction,
    ReminderIn,
)
from app.modules.photos.router import photo_out
from app.modules.users.models import User

router = APIRouter()

# Every query binds :me (the caller) and :lat/:lon (NULL unless a distance was asked for).
_COLUMNS = """
    e.id, e.community_id, e.kind, e.name, e.description, e.starts_at, e.place, e.type, e.status,
    e.capacity, e.created_at, e.created_by AS organizer_id,
    e.posted_at, e.caption, e.story, e.reminder_at, e.reminder_message,
    CASE WHEN e.capacity IS NULL THEN NULL
         ELSE e.capacity - (SELECT count(*) FROM event_participants sp
                             WHERE sp.event_id = e.id AND sp.role = 'participant'
                               AND sp.status = 'accepted')
    END AS spots_left,
    EXISTS(SELECT 1 FROM charities ch WHERE ch.user_id = e.created_by
            AND ch.verification_status = 'verified') AS organizer_is_charity,
    ST_Y(e.location::geometry) AS lat, ST_X(e.location::geometry) AS lon,
    (SELECT count(*) FROM event_participants p WHERE p.event_id = e.id) AS participant_count,
    (SELECT coalesce(json_agg(json_build_object('id', u.id, 'name', u.name, 'role', p.role,
                                                'status', p.status, 'photo_key', u.photo_key)
                              ORDER BY p.role = 'organizer' DESC, u.name), '[]')
       FROM event_participants p JOIN users u ON u.id = p.user_id
      WHERE p.event_id = e.id) AS participants,
    (SELECT c.id FROM chats c WHERE c.event_id = e.id) AS chat_id,
    CASE WHEN CAST(:lat AS float8) IS NULL OR e.location IS NULL THEN NULL
         ELSE round((ST_Distance(e.location, ST_SetSRID(ST_MakePoint(CAST(:lon AS float8),
                     CAST(:lat AS float8)), 4326)::geography) / 1000.0)::numeric, 2)::float
    END AS distance_km,
    (SELECT coalesce(json_agg(json_build_object('slug', t.slug, 'name', t.name, 'unit', t.unit,
                                                'amount', i.amount) ORDER BY t.slug), '[]')
       FROM event_impact_tags i JOIN impact_tags t ON t.id = i.tag_id
      WHERE i.event_id = e.id) AS impacts,
    (SELECT coalesce(json_object_agg(r.reaction, r.n), '{}')
       FROM (SELECT reaction, count(*) AS n FROM event_reactions
              WHERE event_id = e.id GROUP BY reaction) r) AS reactions,
    ARRAY(SELECT reaction FROM event_reactions
           WHERE event_id = e.id AND user_id = :me ORDER BY reaction) AS my_reactions,
    (SELECT coalesce(json_agg(json_build_object('id', ph.id, 'storage_key', ph.storage_key,
                                                'uploaded_by', ph.uploaded_by, 'width', ph.width,
                                                'height', ph.height, 'position', ph.position,
                                                'created_at', ph.created_at)
                              ORDER BY ph.position, ph.created_at), '[]')
       FROM photos ph WHERE ph.event_id = e.id) AS photos
"""


# A "call for people" card is shown in the newsfeed only while it is still true: the event is planned,
# has not started and has spots left. Shared with the news router.
ACTIVE_REMINDER = """(
    e.reminder_at IS NOT NULL
    AND ((e.kind = 'event' AND e.status = 'planned') OR (e.kind = 'need' AND e.status = 'open'))
    AND (e.starts_at IS NULL OR e.starts_at > now())
    AND (e.capacity IS NULL OR e.capacity > (
        SELECT count(*) FROM event_participants sp
         WHERE sp.event_id = e.id AND sp.role = 'participant' AND sp.status = 'accepted'))
)"""

REMINDER_COOLDOWN_HOURS = 24


def select_events(
    session: Session,
    me: uuid.UUID,
    where: str,
    params: dict,
    order: str = "e.starts_at ASC NULLS LAST, e.created_at, e.id",
    lat: float | None = None,
    lon: float | None = None,
) -> list[dict]:
    """Shared by the events and news routers so a post looks the same everywhere."""
    rows = session.execute(
        text(f"SELECT {_COLUMNS} FROM events e WHERE {where} ORDER BY {order}"),
        {**params, "me": me, "lat": lat, "lon": lon},
    ).mappings()
    return [{**r, "photos": [photo_out(ph) for ph in r["photos"]]} for r in rows]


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


def _is_organizer(session: Session, event_id: uuid.UUID, user_id: uuid.UUID) -> bool:
    return (
        session.execute(
            text(
                "SELECT 1 FROM event_participants "
                "WHERE event_id = :e AND user_id = :u AND role = 'organizer'"
            ),
            {"e": event_id, "u": user_id},
        ).first()
        is not None
    )


def _get_event_or_404(session: Session, event_id: uuid.UUID, me: uuid.UUID) -> dict:
    rows = select_events(session, me, "e.id = :id", {"id": event_id})
    if not rows:
        raise HTTPException(status_code=404, detail="Event not found")
    return rows[0]


def _require_member(session: Session, event: dict, user_id: uuid.UUID) -> None:
    if not _is_member(session, event["community_id"], user_id):
        raise HTTPException(status_code=403, detail="Not a member of this community")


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
            INSERT INTO events (community_id, kind, name, description, starts_at, place, location,
                                type, capacity, status, created_by)
            VALUES (:community_id, :kind, :name, :description, :starts_at, :place,
                    CASE WHEN CAST(:lat AS float8) IS NULL THEN NULL
                         ELSE ST_SetSRID(ST_MakePoint(CAST(:lon AS float8),
                                                      CAST(:lat AS float8)), 4326)::geography
                    END,
                    :type, :capacity, :status, :user_id)
            RETURNING id
            """
        ),
        {
            **body.model_dump(),
            "community_id": community_id,
            "user_id": user.id,
            "status": "planned" if body.kind == "event" else "open",
        },
    ).scalar_one()
    session.execute(
        text("INSERT INTO event_participants (event_id, user_id, role) VALUES (:e, :u, 'organizer')"),
        {"e": event_id, "u": user.id},
    )
    session.execute(text("INSERT INTO chats (kind, event_id) VALUES ('event', :e)"), {"e": event_id})
    result = _get_event_or_404(session, event_id, user.id)
    session.commit()
    return result


_EDITABLE = ("name", "description", "starts_at", "place", "type", "capacity")


@router.patch("/events/{event_id}", response_model=EventOut)
def update_event(
    event_id: uuid.UUID,
    body: EventUpdate,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    """Organizer edits a planned event. Only the fields that were sent change."""
    event = _get_event_or_404(session, event_id, user.id)
    if not _is_organizer(session, event_id, user.id):
        raise HTTPException(status_code=403, detail="Only the organizer can edit the event")
    if event["kind"] != "event" or event["status"] != "planned":
        raise HTTPException(status_code=409, detail="Only a planned event can be edited")
    sent = body.model_fields_set
    if body.capacity is not None:
        joined = sum(1 for p in event["participants"] if p["role"] == "participant")
        if body.capacity < joined:
            raise HTTPException(
                status_code=422, detail=f"{joined} people already joined, capacity cannot be lower"
            )
    sets = [f"{column} = :{column}" for column in _EDITABLE if column in sent]
    params: dict = {column: getattr(body, column) for column in _EDITABLE if column in sent}
    if "lat" in sent:
        sets.append(
            "location = CASE WHEN CAST(:lat AS float8) IS NULL THEN NULL ELSE "
            "ST_SetSRID(ST_MakePoint(CAST(:lon AS float8), CAST(:lat AS float8)), 4326)::geography END"
        )
        params.update(lat=body.lat, lon=body.lon)
    if sets:
        session.execute(
            text(f"UPDATE events SET {', '.join(sets)} WHERE id = :e"), {**params, "e": event_id}
        )
    result = _get_event_or_404(session, event_id, user.id)
    session.commit()
    return result


@router.get("/communities/{community_id}/events", response_model=list[EventOut])
def list_community_events(
    community_id: uuid.UUID,
    kind: Kind | None = None,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> list[dict]:
    if not _community_exists(session, community_id):
        raise HTTPException(status_code=404, detail="Community not found")
    return select_events(
        session,
        user.id,
        "e.community_id = :c AND (CAST(:kind AS text) IS NULL OR e.kind = :kind)",
        {"c": community_id, "kind": kind},
    )


@router.get("/events", response_model=list[EventOut])
def list_my_events(
    kind: Kind | None = None,
    lat: float | None = Query(default=None, ge=-90, le=90),
    lon: float | None = Query(default=None, ge=-180, le=180),
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> list[dict]:
    """All posts in the communities the caller is a member of. lat/lon add distance_km."""
    if (lat is None) != (lon is None):
        raise HTTPException(status_code=422, detail="lat and lon must be given together")
    return select_events(
        session,
        user.id,
        "e.community_id IN (SELECT community_id FROM memberships WHERE user_id = :me) "
        "AND (CAST(:kind AS text) IS NULL OR e.kind = :kind)",
        {"kind": kind},
        lat=lat,
        lon=lon,
    )


@router.get("/events/{event_id}", response_model=EventOut)
def get_event(
    event_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    return _get_event_or_404(session, event_id, user.id)


@router.post("/events/{event_id}/join", status_code=204)
def join_event(
    event_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    event = _get_event_or_404(session, event_id, user.id)
    _require_member(session, event, user.id)
    if any(p["id"] == str(user.id) for p in event["participants"]):
        return Response(status_code=204)
    if event["status"] not in ("planned", "open"):
        raise HTTPException(status_code=409, detail="This post is no longer open")
    joined = sum(1 for p in event["participants"] if p["role"] == "participant")
    if event["capacity"] is not None and joined >= event["capacity"]:
        raise HTTPException(status_code=409, detail="This post is full")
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
    _get_event_or_404(session, event_id, user.id)
    deleted = session.execute(
        text(
            "DELETE FROM event_participants "
            "WHERE event_id = :e AND user_id = :u AND role <> 'organizer'"
        ),
        {"e": event_id, "u": user.id},
    )
    if deleted.rowcount == 0 and _is_organizer(session, event_id, user.id):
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
    event = _get_event_or_404(session, event_id, user.id)
    if not _is_organizer(session, event_id, user.id):
        raise HTTPException(status_code=403, detail="Only the organizer can change the status")
    allowed = EVENT_STATUSES if event["kind"] == "event" else NEED_OFFER_STATUSES
    if body.status not in allowed:
        raise HTTPException(
            status_code=422, detail=f"A {event['kind']} can only be {', '.join(allowed)}"
        )
    if event["posted_at"] is not None and body.status != event["status"]:
        raise HTTPException(status_code=409, detail="A posted event cannot change its status")
    session.execute(
        text("UPDATE events SET status = :s WHERE id = :e"), {"s": body.status, "e": event_id}
    )
    result = _get_event_or_404(session, event_id, user.id)
    session.commit()
    return result


@router.post("/events/{event_id}/post", response_model=EventOut)
def post_event(
    event_id: uuid.UUID,
    body: EventPost,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    """Puts a finished event in the newsfeed, with a caption, a story and its impact."""
    event = _get_event_or_404(session, event_id, user.id)
    if not _is_organizer(session, event_id, user.id):
        raise HTTPException(status_code=403, detail="Only the organizer can post the event")
    # An event is finished when it took place, a request or offer when it is done.
    if event["status"] != ("took_place" if event["kind"] == "event" else "done"):
        raise HTTPException(status_code=409, detail="Only a finished event, request or offer can be posted")
    if event["posted_at"] is not None:
        raise HTTPException(status_code=409, detail="The event is already posted")
    tags = dict(session.execute(text("SELECT slug, id FROM impact_tags")).all())
    unknown = sorted({i.tag for i in body.impacts} - set(tags))
    if unknown:
        raise HTTPException(status_code=422, detail=f"Unknown impact tags: {', '.join(unknown)}")
    session.execute(
        text(
            "UPDATE events SET posted_at = now(), caption = :caption, story = :story WHERE id = :e"
        ),
        {"caption": body.caption, "story": body.story, "e": event_id},
    )
    for impact in body.impacts:
        session.execute(
            text(
                "INSERT INTO event_impact_tags (event_id, tag_id, amount) VALUES (:e, :t, :a) "
                "ON CONFLICT (event_id, tag_id) DO UPDATE SET amount = EXCLUDED.amount"
            ),
            {"e": event_id, "t": tags[impact.tag], "a": impact.amount},
        )
    result = _get_event_or_404(session, event_id, user.id)
    session.commit()
    return result


@router.patch("/events/{event_id}/post", response_model=EventOut)
def edit_post(
    event_id: uuid.UUID,
    body: EventPost,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    """The organizer changes the news post of an event: caption, story and impact are replaced by what is sent."""
    event = _get_event_or_404(session, event_id, user.id)
    if not _is_organizer(session, event_id, user.id):
        raise HTTPException(status_code=403, detail="Only the organizer can edit the post")
    if event["posted_at"] is None:
        raise HTTPException(status_code=409, detail="The event is not posted yet")
    tags = dict(session.execute(text("SELECT slug, id FROM impact_tags")).all())
    unknown = sorted({i.tag for i in body.impacts} - set(tags))
    if unknown:
        raise HTTPException(status_code=422, detail=f"Unknown impact tags: {', '.join(unknown)}")
    session.execute(
        text("UPDATE events SET caption = :caption, story = :story WHERE id = :e"),
        {"caption": body.caption, "story": body.story, "e": event_id},
    )
    session.execute(text("DELETE FROM event_impact_tags WHERE event_id = :e"), {"e": event_id})
    for impact in body.impacts:
        session.execute(
            text(
                "INSERT INTO event_impact_tags (event_id, tag_id, amount) VALUES (:e, :t, :a) "
                "ON CONFLICT (event_id, tag_id) DO UPDATE SET amount = EXCLUDED.amount"
            ),
            {"e": event_id, "t": tags[impact.tag], "a": impact.amount},
        )
    result = _get_event_or_404(session, event_id, user.id)
    session.commit()
    return result


@router.post("/events/{event_id}/reminder", response_model=EventOut)
def send_reminder(
    event_id: uuid.UUID,
    body: ReminderIn,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    """Organizer calls for more people: the event shows as a card in the community newsfeed."""
    event = _get_event_or_404(session, event_id, user.id)
    if not _is_organizer(session, event_id, user.id):
        raise HTTPException(status_code=403, detail="Only the organizer can send a reminder")
    if (event["kind"], event["status"]) not in (("event", "planned"), ("need", "open")):
        raise HTTPException(status_code=409, detail="Only a planned event or an open request can send a reminder")
    if event["starts_at"] is not None and event["starts_at"] <= datetime.now(timezone.utc):
        raise HTTPException(status_code=409, detail="The event already started")
    if event["spots_left"] is not None and event["spots_left"] <= 0:
        raise HTTPException(status_code=409, detail="The event is full")
    recent = session.execute(
        text(
            "SELECT 1 FROM events WHERE id = :e AND reminder_at > "
            f"now() - interval '{REMINDER_COOLDOWN_HOURS} hours'"
        ),
        {"e": event_id},
    ).first()
    if recent:
        raise HTTPException(status_code=409, detail="A reminder was sent in the last 24 hours")
    session.execute(
        text("UPDATE events SET reminder_at = now(), reminder_message = :m WHERE id = :e"),
        {"m": body.message, "e": event_id},
    )
    result = _get_event_or_404(session, event_id, user.id)
    session.commit()
    return result


@router.delete("/events/{event_id}/reminder", status_code=204)
def clear_reminder(
    event_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    _get_event_or_404(session, event_id, user.id)
    if not _is_organizer(session, event_id, user.id):
        raise HTTPException(status_code=403, detail="Only the organizer can remove the reminder")
    session.execute(
        text("UPDATE events SET reminder_at = NULL, reminder_message = NULL WHERE id = :e"),
        {"e": event_id},
    )
    session.commit()
    return Response(status_code=204)


@router.put("/events/{event_id}/reactions/{reaction}", status_code=204)
def add_reaction(
    event_id: uuid.UUID,
    reaction: Reaction,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    event = _get_event_or_404(session, event_id, user.id)
    _require_member(session, event, user.id)
    session.execute(
        text(
            "INSERT INTO event_reactions (event_id, user_id, reaction) VALUES (:e, :u, :r) "
            "ON CONFLICT DO NOTHING"
        ),
        {"e": event_id, "u": user.id, "r": reaction},
    )
    session.commit()
    return Response(status_code=204)


@router.delete("/events/{event_id}/reactions/{reaction}", status_code=204)
def remove_reaction(
    event_id: uuid.UUID,
    reaction: Reaction,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    _get_event_or_404(session, event_id, user.id)
    session.execute(
        text("DELETE FROM event_reactions WHERE event_id = :e AND user_id = :u AND reaction = :r"),
        {"e": event_id, "u": user.id, "r": reaction},
    )
    session.commit()
    return Response(status_code=204)
