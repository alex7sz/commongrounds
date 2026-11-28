import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field


class ChatMemberOut(BaseModel):
    id: uuid.UUID
    name: str | None


class MessageOut(BaseModel):
    id: uuid.UUID
    chat_id: uuid.UUID
    # None when the sender deleted their account.
    user_id: uuid.UUID | None
    user_name: str | None
    text: str
    created_at: datetime


class ChatOut(BaseModel):
    id: uuid.UUID
    kind: Literal["event", "community", "direct"]
    title: str | None
    event_id: uuid.UUID | None
    # Kind of the post an event chat belongs to (event, need, offer) and its category.
    event_kind: str | None
    event_type: str | None
    # The event's community for event chats, the community for community chats, None for direct chats.
    community_id: uuid.UUID | None
    members: list[ChatMemberOut]
    last_message: MessageOut | None
    unread: int


class MessageCreate(BaseModel):
    text: str = Field(min_length=1, max_length=4000)


class DirectChatCreate(BaseModel):
    user_id: uuid.UUID
