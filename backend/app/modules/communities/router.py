import json
import uuid

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.db import get_session
from app.modules.communities.schemas import (
    CommunityCreate,
    CommunityOut,
    CommunityUpdate,
    MemberOut,
    MemberRoleUpdate,
    NearbyCommunityOut,
)
from app.modules.users.models import User

router = APIRouter()

# Every query binds :me (the caller).
_COLUMNS = """
    c.id, c.name, c.description, c.kind, c.slug, c.radius_m, c.boundary, c.created_at,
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


def _require_admin(session: Session, community_id: uuid.UUID, me: uuid.UUID) -> None:
    """404 for an unknown community, 403 unless the caller is one of its admins."""
    role = session.execute(
        text(
            "SELECT (SELECT m.role FROM memberships m WHERE m.community_id = c.id AND m.user_id = :me) "
            "FROM communities c WHERE c.id = :id"
        ),
        {"id": community_id, "me": me},
    )
    row = role.first()
    if row is None:
        raise HTTPException(status_code=404, detail="Community not found")
    if row[0] != "admin":
        raise HTTPException(status_code=403, detail="Only admins can do this")


# Same type and name within this distance, or (city/neighborhood) centers this close, count as the same community.
DUPLICATE_NAME_KM = 25
DUPLICATE_CENTER_M = 500


def _reject_duplicate(
    session: Session, name: str, kind: str, lat: float, lon: float, exclude: uuid.UUID | None = None
) -> None:
    """409 when a community like this already exists, so the same one is not created twice."""
    existing = session.execute(
        text(
            """
            SELECT c.name FROM communities c,
                 (SELECT ST_SetSRID(ST_MakePoint(:lon, :lat), 4326)::geography AS p) q
            WHERE c.kind = :kind
              AND (CAST(:exclude AS uuid) IS NULL OR c.id <> CAST(:exclude AS uuid))
              AND ((lower(btrim(c.name)) = lower(btrim(:name)) AND ST_DWithin(c.location, q.p, :name_m))
                   OR (:kind <> 'interest' AND ST_DWithin(c.location, q.p, :center_m)))
            LIMIT 1
            """
        ),
        {"name": name, "kind": kind, "lat": lat, "lon": lon, "exclude": exclude,
         "name_m": DUPLICATE_NAME_KM * 1000, "center_m": DUPLICATE_CENTER_M},
    ).scalar_one_or_none()
    if existing is not None:
        raise HTTPException(status_code=409, detail=f"“{existing}” already exists nearby. Join it instead.")


def _admin_count(session: Session, community_id: uuid.UUID) -> int:
    return session.execute(
        text("SELECT count(*) FROM memberships WHERE community_id = :c AND role = 'admin'"),
        {"c": community_id},
    ).scalar_one()


def _role_of(session: Session, community_id: uuid.UUID, user_id: uuid.UUID) -> str | None:
    return session.execute(
        text("SELECT role FROM memberships WHERE community_id = :c AND user_id = :u"),
        {"c": community_id, "u": user_id},
    ).scalar_one_or_none()


@router.post("/communities", response_model=CommunityOut, status_code=201)
def create_community(
    body: CommunityCreate,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    _reject_duplicate(session, body.name, body.kind, body.lat, body.lon)
    community_id = session.execute(
        text(
            """
            INSERT INTO communities (name, description, kind, location, radius_m, boundary, created_by)
            VALUES (:name, :description, :kind,
                    ST_SetSRID(ST_MakePoint(:lon, :lat), 4326)::geography, :radius_m,
                    CAST(:boundary AS jsonb), :user_id)
            RETURNING id
            """
        ),
        {
            **body.model_dump(exclude={"boundary"}),
            "boundary": json.dumps(body.boundary) if body.boundary else None,
            "user_id": user.id,
        },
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


@router.patch("/communities/{community_id}", response_model=CommunityOut)
def update_community(
    community_id: uuid.UUID,
    body: CommunityUpdate,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    _require_admin(session, community_id, user.id)
    sent = body.model_fields_set
    slug = session.execute(
        text("SELECT slug FROM communities WHERE id = :id"), {"id": community_id}
    ).scalar_one()
    if slug and sent & {"lat", "lon", "radius_m", "boundary"}:
        raise HTTPException(status_code=403, detail="The location of this community can't be changed")
    if ("lat" in sent) != ("lon" in sent):
        raise HTTPException(status_code=422, detail="lat and lon go together")
    if sent & {"name", "lat", "lon"}:
        current = session.execute(
            text("SELECT name, kind, ST_Y(location::geometry) AS lat, ST_X(location::geometry) AS lon "
                 "FROM communities WHERE id = :id"),
            {"id": community_id},
        ).mappings().one()
        # Editing only the description (the app always sends the name) must not trip over old duplicates.
        changed = "lat" in sent or (body.name is not None and body.name != current["name"])
        if changed:
            _reject_duplicate(
                session,
                body.name if body.name is not None else current["name"],
                current["kind"],
                body.lat if body.lat is not None else current["lat"],
                body.lon if body.lon is not None else current["lon"],
                exclude=community_id,
            )
    sets, params = [], {"id": community_id}
    for column in ("name", "description", "radius_m"):
        if column in sent and (column == "description" or getattr(body, column) is not None):
            sets.append(f"{column} = :{column}")
            params[column] = getattr(body, column)
    if "lat" in sent and body.lat is not None and body.lon is not None:
        sets.append("location = ST_SetSRID(ST_MakePoint(:lon, :lat), 4326)::geography")
        params.update(lat=body.lat, lon=body.lon)
    if "boundary" in sent:
        sets.append("boundary = CAST(:boundary AS jsonb)")
        params["boundary"] = json.dumps(body.boundary) if body.boundary else None
    if sets:
        session.execute(text(f"UPDATE communities SET {', '.join(sets)} WHERE id = :id"), params)
    result = _get_or_404(session, community_id, user.id)
    session.commit()
    return result


@router.delete("/communities/{community_id}", status_code=204)
def delete_community(
    community_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    _require_admin(session, community_id, user.id)
    slug = session.execute(
        text("SELECT slug FROM communities WHERE id = :id"), {"id": community_id}
    ).scalar_one()
    if slug:
        raise HTTPException(status_code=403, detail="This community can't be deleted")
    session.execute(text("DELETE FROM communities WHERE id = :id"), {"id": community_id})
    session.commit()
    return Response(status_code=204)


@router.get("/communities/{community_id}/members", response_model=list[MemberOut])
def list_members(
    community_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> list[dict]:
    _get_or_404(session, community_id, user.id)
    if _role_of(session, community_id, user.id) is None:
        raise HTTPException(status_code=403, detail="Join the community to see its members")
    rows = session.execute(
        text(
            """
            SELECT u.id AS user_id, coalesce(u.name, 'Neighbor') AS name, u.photo_key, m.role, m.joined_at
            FROM memberships m JOIN users u ON u.id = m.user_id
            WHERE m.community_id = :c
            ORDER BY (m.role = 'admin') DESC, m.joined_at, u.id
            """
        ),
        {"c": community_id},
    ).mappings()
    return [dict(r) for r in rows]


@router.patch("/communities/{community_id}/members/{user_id}", response_model=MemberOut)
def set_member_role(
    community_id: uuid.UUID,
    user_id: uuid.UUID,
    body: MemberRoleUpdate,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    _require_admin(session, community_id, user.id)
    current = _role_of(session, community_id, user_id)
    if current is None:
        raise HTTPException(status_code=404, detail="Member not found")
    if current == "admin" and body.role == "member" and _admin_count(session, community_id) <= 1:
        raise HTTPException(status_code=409, detail="A community needs at least one admin")
    session.execute(
        text("UPDATE memberships SET role = :r WHERE community_id = :c AND user_id = :u"),
        {"r": body.role, "c": community_id, "u": user_id},
    )
    row = session.execute(
        text(
            "SELECT u.id AS user_id, coalesce(u.name, 'Neighbor') AS name, u.photo_key, m.role, m.joined_at "
            "FROM memberships m JOIN users u ON u.id = m.user_id "
            "WHERE m.community_id = :c AND m.user_id = :u"
        ),
        {"c": community_id, "u": user_id},
    ).mappings().one()
    session.commit()
    return dict(row)


@router.delete("/communities/{community_id}/members/{user_id}", status_code=204)
def remove_member(
    community_id: uuid.UUID,
    user_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    _require_admin(session, community_id, user.id)
    current = _role_of(session, community_id, user_id)
    if current is None:
        raise HTTPException(status_code=404, detail="Member not found")
    if current == "admin" and _admin_count(session, community_id) <= 1:
        raise HTTPException(status_code=409, detail="A community needs at least one admin")
    session.execute(
        text("DELETE FROM memberships WHERE community_id = :c AND user_id = :u"),
        {"c": community_id, "u": user_id},
    )
    session.commit()
    return Response(status_code=204)


@router.post("/communities/{community_id}/leave", status_code=204)
def leave_community(
    community_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    if _role_of(session, community_id, user.id) == "admin" and _admin_count(session, community_id) <= 1:
        raise HTTPException(
            status_code=409,
            detail="You are the only admin. Make someone else admin first, or delete the community.",
        )
    session.execute(
        text("DELETE FROM memberships WHERE community_id = :c AND user_id = :u"),
        {"c": community_id, "u": user.id},
    )
    session.commit()
    return Response(status_code=204)
