import uuid

from sqlalchemy import text

from app.core.db import Base
from app.modules.communities.models import Community
from app.modules.chat.models import Chat, ChatMember, ChatRead
from app.modules.events.models import Event, EventReaction
from app.modules.impact.models import EventImpactTag, ImpactTag
from app.modules.photos.models import Photo
from app.modules.users.models import User
from app.modules.notifications.models import DeviceToken


def saved_now(db):
    return db.execute(text("SELECT now()")).scalar_one()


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
    event = Event(community_id=community_id, name="Coats", kind="offer", status="open", capacity=3, place="Hof")
    tag = ImpactTag(slug=f"t-{uuid.uuid4()}", name="Test tag", unit="things")
    db.add_all([event, tag])
    db.flush()
    photo = Photo(event_id=event.id, uploaded_by=user.id, storage_key="k/1.jpg", content_type="image/jpeg")
    db.add_all(
        [
            photo,
            EventImpactTag(event_id=event.id, tag_id=tag.id, amount=4),
            EventReaction(event_id=event.id, user_id=user.id, reaction="heart"),
        ]
    )
    chat = Chat(kind="direct", direct_key=f"k-{uuid.uuid4()}")
    db.add(chat)
    db.flush()
    db.add_all([ChatMember(chat_id=chat.id, user_id=user.id), ChatRead(chat_id=chat.id, user_id=user.id, last_read_at=saved_now(db))])
    db.add(DeviceToken(user_id=user.id, token="a" * 32))
    db.flush()
    db.expire_all()

    saved = db.get(Photo, photo.id)
    assert saved.event_id == event.id
    assert saved.storage_key == "k/1.jpg" and saved.content_type == "image/jpeg"
    assert saved.created_at is not None
    saved_event = db.get(Event, event.id)
    assert (saved_event.kind, saved_event.capacity, saved_event.place) == ("offer", 3, "Hof")
    assert db.get(ImpactTag, tag.id).slug == tag.slug
    assert db.get(EventImpactTag, (event.id, tag.id)).amount == 4
    assert db.get(EventReaction, (event.id, user.id, "heart")) is not None
    assert db.get(ChatMember, (chat.id, user.id)) is not None
    assert db.get(ChatRead, (chat.id, user.id)) is not None
    assert db.get(DeviceToken, (user.id, "a" * 32)) is not None
    assert db.get(Community, community_id) is not None


EXPECTED_TABLES = {
    "users", "communities", "memberships", "events", "event_participants", "event_reactions",
    "chats", "chat_members", "chat_reads", "messages", "photos", "impact_tags", "event_impact_tags", "device_tokens", "charities", "charity_reports", "auth_tokens",
}

# PostGIS geography columns are deliberately unmapped; routers use raw SQL for them.
INTENTIONALLY_UNMAPPED = {("communities", "location"), ("events", "location")}


def test_orm_models_match_database_columns(db):
    # import every model module explicitly so no table depends on import side effects
    import app.modules.chat.models  # noqa: F401
    import app.modules.communities.models  # noqa: F401
    import app.modules.events.models  # noqa: F401
    import app.modules.impact.models  # noqa: F401
    import app.modules.photos.models  # noqa: F401
    import app.modules.users.models  # noqa: F401
    import app.modules.notifications.models  # noqa: F401

    assert set(Base.metadata.tables) == EXPECTED_TABLES

    db_columns: dict[str, dict[str, bool]] = {}
    for table, column, nullable in db.execute(
        text(
            "SELECT table_name, column_name, is_nullable = 'YES' FROM information_schema.columns "
            "WHERE table_schema = current_schema()"
        )
    ):
        db_columns.setdefault(table, {})[column] = nullable

    rules = {
        (t, c): rule
        for t, c, rule in db.execute(
            text(
                """
                SELECT kcu.table_name, kcu.column_name, rc.delete_rule
                FROM information_schema.referential_constraints rc
                JOIN information_schema.key_column_usage kcu
                  ON kcu.constraint_name = rc.constraint_name
                 AND kcu.constraint_schema = rc.constraint_schema
                WHERE kcu.table_schema = current_schema()
                """
            )
        )
    }

    for name, table in Base.metadata.tables.items():
        actual = {
            c: n for c, n in db_columns.get(name, {}).items() if (name, c) not in INTENTIONALLY_UNMAPPED
        }
        assert {c.name for c in table.columns} == set(actual), f"{name}: column sets differ"
        for column in table.columns:
            assert column.nullable == actual[column.name], f"{name}.{column.name}: nullable differs"
            for fk in column.foreign_keys:
                expected = (fk.ondelete or "NO ACTION").upper()
                assert rules.get((name, column.name)) == expected, (
                    f"{name}.{column.name}: ON DELETE {expected} in ORM, "
                    f"{rules.get((name, column.name))} in database"
                )
