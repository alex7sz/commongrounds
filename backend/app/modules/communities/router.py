import uuid

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.db import get_session
from app.modules.communities.schemas import CommunityCreate, CommunityOut, NearbyCommunityOut
from app.modules.users.models import User

router = APIRouter(prefix="/communities")

_COLUMNS = """
    c.id, c.name, c.description, c.radius_m, c.created_at,
    ST_Y(c.location::geometry) AS lat, ST_X(c.location::geometry) AS lon,
    (SELECT count(*) FROM memberships m WHERE m.community_id = c.id) AS member_count
"""


def _get_or_404(session: Session, community_id: uuid.UUID) -> dict:
    row = session.execute(
        text(f"SELECT {_COLUMNS} FROM communities c WHERE c.id = :id"), {"id": community_id}
    ).mappings().first()
    if row is None:
        raise HTTPException(status_code=404, detail="Community not found")
    return dict(row)


@router.post("", response_model=CommunityOut, status_code=201)
def create_community(
    body: CommunityCreate,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    community_id = session.execute(
        text(
            """
            INSERT INTO communities (name, description, location, radius_m, created_by)
            VALUES (:name, :description,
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
    result = _get_or_404(session, community_id)
    session.commit()
    return result


# Declared before "/{community_id}" so "nearby" is not parsed as an id.
@router.get("/nearby", response_model=list[NearbyCommunityOut])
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
        {"lat": lat, "lon": lon, "max_m": max_km * 1000},
    ).mappings()
    return [dict(r) for r in rows]


@router.get("/{community_id}", response_model=CommunityOut)
def get_community(
    community_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    return _get_or_404(session, community_id)


@router.post("/{community_id}/join", status_code=204)
def join_community(
    community_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    _get_or_404(session, community_id)
    session.execute(
        text(
            "INSERT INTO memberships (community_id, user_id) VALUES (:c, :u) "
            "ON CONFLICT DO NOTHING"
        ),
        {"c": community_id, "u": user.id},
    )
    session.commit()
    return Response(status_code=204)


@router.post("/{community_id}/leave", status_code=204)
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
