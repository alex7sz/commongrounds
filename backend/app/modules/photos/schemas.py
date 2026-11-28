import uuid
from datetime import datetime

from pydantic import BaseModel


class PhotoOut(BaseModel):
    id: uuid.UUID
    url: str
    uploaded_by: uuid.UUID | None
    width: int | None
    height: int | None
    position: int
    created_at: datetime
