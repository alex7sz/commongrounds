import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field, model_validator

from app.core.storage import with_photo_url
from app.modules.photos.schemas import PhotoOut

# A post is an event (meet up), a need (someone, e.g. a charity, is searching for something)
# or an offer (someone gives something away). All three live in the events table.
Kind = Literal["event", "need", "offer"]
Reaction = Literal["party", "heart", "wow"]

EVENT_STATUSES = ("planned", "took_place", "cancelled")
NEED_OFFER_STATUSES = ("open", "done", "cancelled")


class EventCreate(BaseModel):
    kind: Kind = "event"
    name: str = Field(min_length=1, max_length=200)
    description: str | None = Field(default=None, max_length=5000)
    starts_at: datetime | None = None
    place: str | None = Field(default=None, max_length=200)
    lat: float | None = Field(default=None, ge=-90, le=90)
    lon: float | None = Field(default=None, ge=-180, le=180)
    # Category: an event type (cleanup, sport, ...) or a need/offer category (food, clothes, ...).
    type: str | None = Field(default=None, max_length=50)
    # Accepted participants it takes, organizer not counted. None means no limit.
    capacity: int | None = Field(default=None, gt=0)

    @model_validator(mode="after")
    def _lat_lon_together(self) -> "EventCreate":
        if (self.lat is None) != (self.lon is None):
            raise ValueError("lat and lon must be given together")
        return self


class EventUpdate(BaseModel):
    """Partial edit of a planned event: only the fields that are sent change (explicit null clears)."""

    name: str | None = Field(default=None, min_length=1, max_length=200)
    description: str | None = Field(default=None, max_length=5000)
    starts_at: datetime | None = None
    place: str | None = Field(default=None, max_length=200)
    lat: float | None = Field(default=None, ge=-90, le=90)
    lon: float | None = Field(default=None, ge=-180, le=180)
    type: str | None = Field(default=None, max_length=50)
    capacity: int | None = Field(default=None, gt=0)

    @model_validator(mode="after")
    def _check(self) -> "EventUpdate":
        if ("lat" in self.model_fields_set) != ("lon" in self.model_fields_set) or (
            (self.lat is None) != (self.lon is None)
        ):
            raise ValueError("lat and lon must be given together")
        if "name" in self.model_fields_set and self.name is None:
            raise ValueError("name cannot be cleared")
        return self


class ReminderIn(BaseModel):
    message: str | None = Field(default=None, max_length=280)


class EventStatusUpdate(BaseModel):
    status: Literal["planned", "took_place", "cancelled", "open", "done"]


class ImpactIn(BaseModel):
    tag: str = Field(min_length=1, description="impact tag slug, see GET /impact-tags")
    amount: float = Field(gt=0)


class EventPost(BaseModel):
    caption: str | None = Field(default=None, max_length=140)
    story: str | None = Field(default=None, max_length=10000)
    impacts: list[ImpactIn] = []


class Participant(BaseModel):
    id: uuid.UUID
    name: str | None
    role: Literal["organizer", "participant"]
    status: Literal["pending", "accepted"]
    photo_url: str | None = None

    _photo = model_validator(mode="before")(classmethod(lambda cls, data: with_photo_url(data)))


class Impact(BaseModel):
    slug: str
    name: str
    unit: str
    amount: float


class EventOut(BaseModel):
    id: uuid.UUID
    community_id: uuid.UUID
    kind: Kind
    name: str
    description: str | None
    starts_at: datetime | None
    place: str | None
    lat: float | None
    lon: float | None
    type: str | None
    status: str
    capacity: int | None
    created_at: datetime
    organizer_id: uuid.UUID | None
    # True when the organizer is a verified charity (powers the "charity only" filter).
    organizer_is_charity: bool = False
    participants: list[Participant]
    participant_count: int
    chat_id: uuid.UUID | None
    # Only set when the list was asked for with lat/lon.
    distance_km: float | None = None
    # Newsfeed fields, set once the organizer posted the event.
    posted_at: datetime | None
    caption: str | None
    story: str | None
    # "Call for people": set while the organizer asks the community for more participants.
    reminder_at: datetime | None = None
    reminder_message: str | None = None
    # Free places left (capacity minus joined participants); None when there is no limit.
    spots_left: int | None = None
    impacts: list[Impact]
    reactions: dict[str, int]
    my_reactions: list[str]
    # Uploaded photos in display order (offers: the owner's photos for the carousel).
    photos: list[PhotoOut]
