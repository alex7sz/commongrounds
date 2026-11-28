import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

CommunityKind = Literal["city", "neighborhood", "interest"]


class CommunityCreate(BaseModel):
    name: str = Field(min_length=1)
    description: str | None = None
    kind: CommunityKind = "neighborhood"
    lat: float = Field(ge=-90, le=90)
    lon: float = Field(ge=-180, le=180)
    radius_m: int = Field(gt=0, le=100_000)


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
