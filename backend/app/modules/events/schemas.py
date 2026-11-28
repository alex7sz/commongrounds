import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field, model_validator


class EventCreate(BaseModel):
    name: str = Field(min_length=1, max_length=200)
    description: str | None = Field(default=None, max_length=5000)
    starts_at: datetime | None = None
    lat: float | None = Field(default=None, ge=-90, le=90)
    lon: float | None = Field(default=None, ge=-180, le=180)
    type: str | None = Field(default=None, max_length=50)

    @model_validator(mode="after")
    def _lat_lon_together(self) -> "EventCreate":
        if (self.lat is None) != (self.lon is None):
            raise ValueError("lat and lon must be given together")
        return self


class EventStatusUpdate(BaseModel):
    status: Literal["planned", "took_place", "cancelled"]


class EventOut(BaseModel):
    id: uuid.UUID
    community_id: uuid.UUID
    name: str
    description: str | None
    starts_at: datetime | None
    lat: float | None
    lon: float | None
    type: str | None
    status: str
    created_at: datetime
    participant_count: int
