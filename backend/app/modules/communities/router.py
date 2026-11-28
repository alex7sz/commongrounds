import uuid

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.db import get_session
from app.modules.communities.schemas import CommunityCreate, CommunityOut, NearbyCommunityOut
from app.modules.users.models import User

router = APIRouter()

# Every query binds :me (the caller).
_COLUMNS = """
    c.id, c.name, c.description, c.kind, c.slug, c.radius_m, c.created_at,
    ST_Y(c.location::geometry) AS lat, ST_X(c.location::geometry) AS lon,
    (SELECT count(*) FROM memberships m WHERE m.community_id = c.id) AS member_count,
    (SELECT m.role FROM memberships m WHERE m.community_id = c.id AND m.user_id = :me) AS role,
    EXISTS (SELECT 1 FROM memberships m WHERE m.community_id = c.id AND m.user_id = :me)
        AS is_member,
    (SELECT ch.id FROM chats ch WHERE ch.community_id = c.id) AS chat_id,
    (SELECT count(*) FROM events e WHERE e.community_id = c.id AND e.posted_at IS NOT NULL)
        AS posted_event_count,
    (SELECT coalesce(json_agg(json_build_object('slug', s.slug, 'name', s.name, 'unit', s.unit,
                                                'amount', s.amount) ORDER BY s.slug), '[]')
       FROM (SELECT t.slug, t.name, t.unit, sum(i.amount) AS amount
               FROM event_impact_tags i
               JOIN impact_tags t ON t.id = i.tag_id
               JOIN events e ON e.id = i.event_id
              WHERE e.community_id = c.id AND e.posted_at IS NOT NULL
              GROUP BY t.slug, t.name, t.unit) s) AS impact
"""


def _get_or_404(session: Session, community_id: uuid.UUID, me: uuid.UUID) -> dict:
    row = session.execute(
        text(f"SELECT {_COLUMNS} FROM communities c WHERE c.id = :id"),
        {"id": community_id, "me": me},
    ).mappings().first()
    if row is None:
        raise HTTPException(status_code=404, detail="Community not found")
    return dict(row)


@router.post("/communities", response_model=CommunityOut, status_code=201)
def create_community(
    body: CommunityCreate,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    community_id = session.execute(
        text(
            """
            INSERT INTO communities (name, description, kind, location, radius_m, created_by)
            VALUES (:name, :description, :kind,
                    ST_SetSRID(ST_MakePoint(:lon, :lat), 4326)::geography, :radius_m, :user_id)
            RETURNING id
            """
        ),
        {**body.model_dump(), "user_id": user.id},
    ).scalar_one()
    session.execute(
        text(
            "INSERT INTO memberships (community_id, user_id, role) VALUES (:c, :u, 'admin')"
        ),
        {"c": community_id, "u": user.id},
    )
    session.execute(
        text("INSERT INTO chats (kind, community_id) VALUES ('community', :c)"), {"c": community_id}
    )
    result = _get_or_404(session, community_id, user.id)
    session.commit()
    return result


@router.get("/me/communities", response_model=list[CommunityOut])
def my_communities(
    user: User = Depends(current_user), session: Session = Depends(get_session)
) -> list[dict]:
    rows = session.execute(
        text(
            f"""
            SELECT {_COLUMNS} FROM communities c
            WHERE c.id IN (SELECT community_id FROM memberships WHERE user_id = :me)
            ORDER BY c.name, c.id
            """
        ),
        {"me": user.id},
    ).mappings()
    return [dict(r) for r in rows]


# Declared before "/{community_id}" so "nearby" is not parsed as an id.
@router.get("/communities/nearby", response_model=list[NearbyCommunityOut])
def nearby_communities(
    lat: float = Query(ge=-90, le=90),
    lon: float = Query(ge=-180, le=180),
    max_km: float = Query(default=25, gt=0),
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> list[dict]:
    rows = session.execute(
        text(
            f"""
            SELECT {_COLUMNS},
                   round((ST_Distance(c.location, p.point) / 1000.0)::numeric, 2)::float
                       AS distance_km
            FROM communities c,
                 (SELECT ST_SetSRID(ST_MakePoint(:lon, :lat), 4326)::geography AS point) p
            WHERE ST_DWithin(c.location, p.point, :max_m)
            ORDER BY ST_Distance(c.location, p.point), c.id
            """
        ),
        {"lat": lat, "lon": lon, "max_m": max_km * 1000, "me": user.id},
    ).mappings()
    return [dict(r) for r in rows]


@router.get("/communities/{community_id}", response_model=CommunityOut)
def get_community(
    community_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    return _get_or_404(session, community_id, user.id)


@router.post("/communities/{community_id}/join", status_code=204)
def join_community(
    community_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    _get_or_404(session, community_id, user.id)
    session.execute(
        text(
            "INSERT INTO memberships (community_id, user_id) VALUES (:c, :u) "
            "ON CONFLICT DO NOTHING"
        ),
        {"c": community_id, "u": user.id},
    )
    session.commit()
    return Response(status_code=204)


@router.post("/communities/{community_id}/leave", status_code=204)
def leave_community(
    community_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    session.execute(
        text("DELETE FROM memberships WHERE community_id = :c AND user_id = :u"),
        {"c": community_id, "u": user.id},
    )
    session.commit()
    return Response(status_code=204)
