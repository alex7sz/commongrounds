from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.db import get_session

router = APIRouter()


class ImpactTagOut(BaseModel):
    slug: str
    name: str
    unit: str


@router.get("/impact-tags", response_model=list[ImpactTagOut])
def list_impact_tags(session: Session = Depends(get_session)) -> list[dict]:
    """The impact metrics an organizer can record when posting an event."""
    rows = session.execute(text("SELECT slug, name, unit FROM impact_tags ORDER BY name")).mappings()
    return [dict(r) for r in rows]
