import uuid
from datetime import datetime

from pydantic import BaseModel, Field


class CommunityCreate(BaseModel):
    name: str = Field(min_length=1)
    description: str | None = None
    lat: float = Field(ge=-90, le=90)
    lon: float = Field(ge=-180, le=180)
    radius_m: int = Field(gt=0, le=100_000)


class CommunityOut(BaseModel):
    id: uuid.UUID
    name: str
    description: str | None
    lat: float
    lon: float
    radius_m: int
    created_at: datetime
    member_count: int


class NearbyCommunityOut(CommunityOut):
    distance_km: float
