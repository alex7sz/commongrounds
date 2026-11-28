import uuid

from sqlalchemy import text

from app.core.db import Base
from app.modules.communities.models import Community
from app.modules.events.models import Event
from app.modules.impact.models import CommunityImpactTag, EventImpactTag, ImpactTag
from app.modules.photos.models import Photo
from app.modules.users.models import User


def test_models_roundtrip(db):
    user = User(apple_sub=f"sub-{uuid.uuid4()}", name="Ada")
    db.add(user)
    db.flush()
    community_id = db.execute(
        text(
            "INSERT INTO communities (name, location, radius_m) VALUES "
            "('c', ST_SetSRID(ST_MakePoint(11.5, 48.1), 4326)::geography, 100) RETURNING id"
        )
    ).scalar_one()
    event = Event(community_id=community_id, name="Cleanup", kind="skill", direction="offer", capacity=3)
    tag = ImpactTag(slug=f"t-{uuid.uuid4()}", name="Test tag")
    db.add_all([event, tag])
    db.flush()
    photo = Photo(event_id=event.id, uploaded_by=user.id, storage_key="k/1.jpg", content_type="image/jpeg")
    db.add_all(
        [
            photo,
            EventImpactTag(event_id=event.id, tag_id=tag.id),
            CommunityImpactTag(community_id=community_id, tag_id=tag.id),
        ]
    )
    db.flush()
    db.expire_all()

    saved = db.get(Photo, photo.id)
    assert saved.event_id == event.id and saved.news_id is None
    assert saved.storage_key == "k/1.jpg" and saved.content_type == "image/jpeg"
    assert saved.created_at is not None
    saved_event = db.get(Event, event.id)
    assert (saved_event.kind, saved_event.direction, saved_event.capacity) == ("skill", "offer", 3)
    assert db.get(ImpactTag, tag.id).slug == tag.slug
    assert db.get(EventImpactTag, (event.id, tag.id)) is not None
    assert db.get(CommunityImpactTag, (community_id, tag.id)) is not None
    assert db.get(Community, community_id) is not None


def test_orm_models_match_database_columns(db):
    rows = db.execute(text("SELECT table_name, column_name FROM information_schema.columns")).all()
    actual: dict[str, set[str]] = {}
    for table, column in rows:
        actual.setdefault(table, set()).add(column)
    assert Base.metadata.tables
    for name, table in Base.metadata.tables.items():
        assert name in actual, f"table {name} missing in database"
        missing = {c.name for c in table.columns} - actual[name]
        assert not missing, f"{name}: ORM columns not in database: {missing}"
