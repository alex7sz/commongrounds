import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field, field_validator, model_validator

from app.core.storage import with_photo_url

CommunityKind = Literal["city", "neighborhood", "interest"]


MAX_BOUNDARY_POINTS = 5000


def _check_boundary(value: dict | None) -> dict | None:
    """Accepts a GeoJSON Polygon or MultiPolygon with valid coordinates and a bounded size."""
    if value is None:
        return None
    kind = value.get("type")
    coords = value.get("coordinates")
    if kind not in ("Polygon", "MultiPolygon") or not isinstance(coords, list) or not coords:
        raise ValueError("boundary must be a GeoJSON Polygon or MultiPolygon")
    polygons = [coords] if kind == "Polygon" else coords
    total = 0
    for polygon in polygons:
        if not isinstance(polygon, list) or not polygon:
            raise ValueError("boundary has an empty polygon")
        for ring in polygon:
            if not isinstance(ring, list) or len(ring) < 4:
                raise ValueError("boundary rings need at least 4 points")
            for point in ring:
                total += 1
                if (
                    not isinstance(point, list)
                    or len(point) < 2
                    or not all(isinstance(v, (int, float)) for v in point[:2])
                    or not (-180 <= point[0] <= 180 and -90 <= point[1] <= 90)
                ):
                    raise ValueError("boundary has an invalid coordinate")
                if total > MAX_BOUNDARY_POINTS:
                    raise ValueError("boundary has too many points")
    return {"type": kind, "coordinates": coords}


class CommunityCreate(BaseModel):
    name: str = Field(min_length=1)
    description: str | None = None
    kind: CommunityKind = "neighborhood"
    lat: float = Field(ge=-90, le=90)
    lon: float = Field(ge=-180, le=180)
    radius_m: int = Field(gt=0, le=100_000)
    boundary: dict | None = None

    _boundary = field_validator("boundary")(lambda cls, v: _check_boundary(v))


class CommunityUpdate(BaseModel):
    """Partial update: omitted fields stay unchanged; `boundary: null` clears the outline."""

    name: str | None = Field(default=None, min_length=1)
    description: str | None = None
    lat: float | None = Field(default=None, ge=-90, le=90)
    lon: float | None = Field(default=None, ge=-180, le=180)
    radius_m: int | None = Field(default=None, gt=0, le=100_000)
    boundary: dict | None = None

    _boundary = field_validator("boundary")(lambda cls, v: _check_boundary(v))


class MemberOut(BaseModel):
    user_id: uuid.UUID
    name: str
    photo_url: str | None = None
    role: Literal["member", "admin"]
    joined_at: datetime

    _photo = model_validator(mode="before")(classmethod(lambda cls, data: with_photo_url(data)))


class MemberRoleUpdate(BaseModel):
    role: Literal["member", "admin"]


class CommunityImpact(BaseModel):
    slug: str
    name: str
    unit: str
    amount: float


class CommunityOut(BaseModel):
    id: uuid.UUID
    name: str
    description: str | None
    kind: CommunityKind
    # Set for seeded communities whose outline is hard-coded in the iOS app.
    slug: str | None
    lat: float
    lon: float
    radius_m: int
    boundary: dict | None
    created_at: datetime
    member_count: int
    is_member: bool
    role: Literal["member", "admin"] | None
    chat_id: uuid.UUID | None
    posted_event_count: int
    # Sum of the impact of the community's posted events, per metric.
    impact: list[CommunityImpact]


class NearbyCommunityOut(CommunityOut):
    distance_km: float
