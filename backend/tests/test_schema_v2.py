import uuid

import pytest
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

CHECK_VIOLATION = "23514"
UNIQUE_VIOLATION = "23505"


def _user(db):
    return db.execute(
        text("INSERT INTO users (apple_sub) VALUES (:s) RETURNING id"),
        {"s": f"sub-{uuid.uuid4()}"},
    ).scalar_one()


def _community(db, user_id=None, radius_m=500):
    return db.execute(
        text(
            "INSERT INTO communities (name, location, radius_m, created_by) "
            "VALUES ('c', ST_GeogFromText('POINT(11.5 48.1)'), :r, :u) RETURNING id"
        ),
        {"r": radius_m, "u": user_id},
    ).scalar_one()


def _event(db, community_id, kind="event", direction=None, capacity=None, status=None, user_id=None):
    sql = (
        "INSERT INTO events (community_id, name, kind, direction, capacity, created_by"
        + (", status" if status else "")
        + ") VALUES (:c, 'e', :k, :d, :cap, :u"
        + (", :st" if status else "")
        + ") RETURNING id"
    )
    params = {"c": community_id, "k": kind, "d": direction, "cap": capacity, "u": user_id}
    if status:
        params["st"] = status
    return db.execute(text(sql), params).scalar_one()


def _news(db, community_id):
    return db.execute(
        text("INSERT INTO news (community_id, name) VALUES (:c, 'n') RETURNING id"),
        {"c": community_id},
    ).scalar_one()


def _reject(db, sql, params=None, sqlstate=CHECK_VIOLATION, constraint=None):
    with pytest.raises(IntegrityError) as exc:
        with db.begin_nested():
            db.execute(text(sql), params or {})
    assert exc.value.orig.sqlstate == sqlstate
    if constraint:
        assert exc.value.orig.diag.constraint_name == constraint


def _accept(db, sql, params=None):
    with db.begin_nested():
        db.execute(text(sql), params or {})


def test_skill_post_without_direction_rejected(db):
    c = _community(db)
    _reject(
        db,
        "INSERT INTO events (community_id, name, kind) VALUES (:c, 'e', 'skill')",
        {"c": c},
        constraint="events_direction_matches_kind",
    )


def test_resource_post_without_direction_rejected(db):
    c = _community(db)
    _reject(
        db,
        "INSERT INTO events (community_id, name, kind) VALUES (:c, 'e', 'resource')",
        {"c": c},
        constraint="events_direction_matches_kind",
    )


def test_event_with_direction_rejected(db):
    c = _community(db)
    _reject(
        db,
        "INSERT INTO events (community_id, name, kind, direction) VALUES (:c, 'e', 'event', 'offer')",
        {"c": c},
        constraint="events_direction_matches_kind",
    )


def test_skill_request_with_direction_accepted(db):
    c = _community(db)
    with db.begin_nested():
        e = _event(db, c, kind="skill", direction="request")
    row = db.execute(text("SELECT kind, direction FROM events WHERE id = :i"), {"i": e}).one()
    assert (row.kind, row.direction) == ("skill", "request")


def test_capacity_zero_rejected(db):
    c = _community(db)
    _reject(
        db,
        "INSERT INTO events (community_id, name, capacity) VALUES (:c, 'e', 0)",
        {"c": c},
        constraint="events_capacity_check",
    )


def test_capacity_negative_rejected(db):
    c = _community(db)
    _reject(
        db,
        "INSERT INTO events (community_id, name, capacity) VALUES (:c, 'e', -3)",
        {"c": c},
        constraint="events_capacity_check",
    )


def test_capacity_null_and_positive_accepted(db):
    c = _community(db)
    a = _event(db, c, capacity=None)
    b = _event(db, c, capacity=10)
    rows = dict(db.execute(text("SELECT id, capacity FROM events WHERE id IN (:a, :b)"), {"a": a, "b": b}).all())
    assert rows[a] is None
    assert rows[b] == 10


def test_status_open_and_done_accepted_invalid_rejected(db):
    c = _community(db)
    for status in ("planned", "took_place", "cancelled", "open", "done"):
        _event(db, c, status=status)
    _reject(
        db,
        "INSERT INTO events (community_id, name, status) VALUES (:c, 'e', 'bogus')",
        {"c": c},
        constraint="events_status_check",
    )


def test_participant_status_defaults_to_accepted_and_rejects_invalid(db):
    u = _user(db)
    e = _event(db, _community(db))
    db.execute(
        text("INSERT INTO event_participants (event_id, user_id, role) VALUES (:e, :u, 'participant')"),
        {"e": e, "u": u},
    )
    status = db.execute(
        text("SELECT status FROM event_participants WHERE event_id = :e AND user_id = :u"),
        {"e": e, "u": u},
    ).scalar_one()
    assert status == "accepted"
    u2 = _user(db)
    _accept(
        db,
        "INSERT INTO event_participants (event_id, user_id, role, status) VALUES (:e, :u, 'participant', 'pending')",
        {"e": e, "u": u2},
    )
    u3 = _user(db)
    _reject(
        db,
        "INSERT INTO event_participants (event_id, user_id, role, status) VALUES (:e, :u, 'participant', 'bogus')",
        {"e": e, "u": u3},
        constraint="event_participants_status_check",
    )


def test_membership_role_defaults_to_member_and_rejects_invalid(db):
    c = _community(db)
    u = _user(db)
    db.execute(text("INSERT INTO memberships (community_id, user_id) VALUES (:c, :u)"), {"c": c, "u": u})
    role = db.execute(
        text("SELECT role FROM memberships WHERE community_id = :c AND user_id = :u"), {"c": c, "u": u}
    ).scalar_one()
    assert role == "member"
    u2 = _user(db)
    _accept(
        db,
        "INSERT INTO memberships (community_id, user_id, role) VALUES (:c, :u, 'admin')",
        {"c": c, "u": u2},
    )
    u3 = _user(db)
    _reject(
        db,
        "INSERT INTO memberships (community_id, user_id, role) VALUES (:c, :u, 'owner')",
        {"c": c, "u": u3},
        constraint="memberships_role_check",
    )


def test_photo_needs_exactly_one_parent(db):
    c = _community(db)
    e = _event(db, c)
    n = _news(db, c)
    insert = (
        "INSERT INTO photos (event_id, news_id, storage_key, content_type) "
        "VALUES (:e, :n, 'k', 'image/jpeg')"
    )
    _reject(db, insert, {"e": e, "n": n}, constraint="photos_exactly_one_parent")
    _reject(db, insert, {"e": None, "n": None}, constraint="photos_exactly_one_parent")
    _accept(db, insert, {"e": e, "n": None})
    _accept(db, insert, {"e": None, "n": n})


def test_impact_tags_seeded_with_eight_slugs(db):
    slugs = {r[0] for r in db.execute(text("SELECT slug FROM impact_tags")).all()}
    assert {
        "environment",
        "accessibility",
        "social-connection",
        "education",
        "health",
        "food-sharing",
        "culture",
        "mobility",
    } <= slugs
    assert len(slugs) >= 8


def test_tag_link_tables_reject_duplicates(db):
    c = _community(db)
    e = _event(db, c)
    tag = db.execute(text("SELECT id FROM impact_tags WHERE slug = 'health'")).scalar_one()
    _accept(db, "INSERT INTO event_impact_tags (event_id, tag_id) VALUES (:e, :t)", {"e": e, "t": tag})
    _reject(
        db,
        "INSERT INTO event_impact_tags (event_id, tag_id) VALUES (:e, :t)",
        {"e": e, "t": tag},
        sqlstate=UNIQUE_VIOLATION,
        constraint="event_impact_tags_pkey",
    )
    _accept(db, "INSERT INTO community_impact_tags (community_id, tag_id) VALUES (:c, :t)", {"c": c, "t": tag})
    _reject(
        db,
        "INSERT INTO community_impact_tags (community_id, tag_id) VALUES (:c, :t)",
        {"c": c, "t": tag},
        sqlstate=UNIQUE_VIOLATION,
        constraint="community_impact_tags_pkey",
    )


def test_second_chat_for_same_event_rejected(db):
    e = _event(db, _community(db))
    _accept(db, "INSERT INTO chats (event_id) VALUES (:e)", {"e": e})
    _reject(
        db,
        "INSERT INTO chats (event_id) VALUES (:e)",
        {"e": e},
        sqlstate=UNIQUE_VIOLATION,
        constraint="chats_event_id_key",
    )


def test_second_chat_for_same_community_rejected(db):
    c = _community(db)
    _accept(db, "INSERT INTO chats (community_id) VALUES (:c)", {"c": c})
    _reject(
        db,
        "INSERT INTO chats (community_id) VALUES (:c)",
        {"c": c},
        sqlstate=UNIQUE_VIOLATION,
        constraint="chats_community_id_key",
    )


def test_radius_bounds_enforced(db):
    insert = (
        "INSERT INTO communities (name, location, radius_m) "
        "VALUES ('c', ST_GeogFromText('POINT(11.5 48.1)'), :r)"
    )
    for bad in (0, 100001):
        _reject(db, insert, {"r": bad}, constraint="communities_radius_m_bounds")
    for good in (1, 100000):
        _accept(db, insert, {"r": good})


def test_pictures_columns_and_user_location_are_gone(db):
    cols = {
        (r[0], r[1])
        for r in db.execute(
            text(
                "SELECT table_name, column_name FROM information_schema.columns "
                "WHERE table_schema = 'public'"
            )
        ).all()
    }
    assert ("events", "pictures") not in cols
    assert ("news", "pictures") not in cols
    assert ("users", "location") not in cols
    assert ("events", "kind") in cols


def test_deleting_user_keeps_their_content(db):
    u = _user(db)
    c = _community(db, user_id=u)
    e = _event(db, c, user_id=u)
    n = _news(db, c)
    db.execute(text("INSERT INTO memberships (community_id, user_id) VALUES (:c, :u)"), {"c": c, "u": u})
    db.execute(
        text("INSERT INTO event_participants (event_id, user_id, role) VALUES (:e, :u, 'organizer')"),
        {"e": e, "u": u},
    )
    chat = db.execute(text("INSERT INTO chats (event_id) VALUES (:e) RETURNING id"), {"e": e}).scalar_one()
    msg = db.execute(
        text("INSERT INTO messages (chat_id, user_id, text) VALUES (:ch, :u, 'hi') RETURNING id"),
        {"ch": chat, "u": u},
    ).scalar_one()
    photo = db.execute(
        text(
            "INSERT INTO photos (news_id, uploaded_by, storage_key, content_type) "
            "VALUES (:n, :u, 'k', 'image/png') RETURNING id"
        ),
        {"n": n, "u": u},
    ).scalar_one()

    db.execute(text("DELETE FROM users WHERE id = :u"), {"u": u})

    assert db.execute(text("SELECT created_by FROM communities WHERE id = :i"), {"i": c}).one() == (None,)
    assert db.execute(text("SELECT created_by FROM events WHERE id = :i"), {"i": e}).one() == (None,)
    assert db.execute(text("SELECT user_id FROM messages WHERE id = :i"), {"i": msg}).one() == (None,)
    assert db.execute(text("SELECT uploaded_by FROM photos WHERE id = :i"), {"i": photo}).one() == (None,)
    assert db.execute(text("SELECT count(*) FROM memberships WHERE community_id = :c"), {"c": c}).scalar_one() == 0
    assert db.execute(text("SELECT count(*) FROM event_participants WHERE event_id = :e"), {"e": e}).scalar_one() == 0
