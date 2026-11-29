import uuid

import pytest
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

CHECK_VIOLATION = "23514"
UNIQUE_VIOLATION = "23505"
NOT_NULL_VIOLATION = "23502"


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


def _event(db, community_id, kind="event", capacity=None, status=None, user_id=None):
    status = status or ("planned" if kind == "event" else "open")
    return db.execute(
        text(
            "INSERT INTO events (community_id, name, kind, capacity, status, created_by) "
            "VALUES (:c, 'e', :k, :cap, :st, :u) RETURNING id"
        ),
        {"c": community_id, "k": kind, "cap": capacity, "st": status, "u": user_id},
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


def test_post_kinds_are_event_need_offer(db):
    c = _community(db)
    for kind in ("event", "need", "offer"):
        _event(db, c, kind=kind)
    _reject(
        db,
        "INSERT INTO events (community_id, name, kind) VALUES (:c, 'e', 'skill')",
        {"c": c},
        constraint="events_kind_check",
    )


def test_status_must_match_kind(db):
    c = _community(db)
    _reject(
        db,
        "INSERT INTO events (community_id, name, kind, status) VALUES (:c, 'e', 'need', 'planned')",
        {"c": c},
        constraint="events_status_matches_kind",
    )
    _reject(
        db,
        "INSERT INTO events (community_id, name, kind, status) VALUES (:c, 'e', 'event', 'open')",
        {"c": c},
        constraint="events_status_matches_kind",
    )


def test_only_finished_posts_can_be_posted(db):
    c = _community(db)
    planned = _event(db, c)
    open_need = _event(db, c, kind="need")
    done = _event(db, c, status="took_place")
    done_need = _event(db, c, kind="need", status="done")
    done_offer = _event(db, c, kind="offer", status="done")
    for e in (planned, open_need):
        _reject(
            db,
            "UPDATE events SET posted_at = now() WHERE id = :e",
            {"e": e},
            constraint="events_posted_only_when_finished",
        )
    for e in (done, done_need, done_offer):
        _accept(db, "UPDATE events SET posted_at = now() WHERE id = :e", {"e": e})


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


def test_statuses_per_kind_accepted_invalid_rejected(db):
    c = _community(db)
    for status in ("planned", "took_place", "cancelled"):
        _event(db, c, status=status)
    for status in ("open", "done", "cancelled"):
        _event(db, c, kind="offer", status=status)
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


def test_photo_needs_an_event(db):
    e = _event(db, _community(db))
    insert = "INSERT INTO photos (event_id, storage_key, content_type) VALUES (:e, 'k', 'image/jpeg')"
    _reject(db, insert, {"e": None}, sqlstate=NOT_NULL_VIOLATION)
    _accept(db, insert, {"e": e})


def test_impact_tags_are_the_three_metrics(db):
    rows = db.execute(text("SELECT slug, unit FROM impact_tags ORDER BY slug")).all()
    assert [tuple(r) for r in rows] == [
        ("donations", "donations"),
        ("km-run", "km run"),
        ("litter-bags", "bags of litter"),
    ]


def test_impact_amount_must_be_positive(db):
    e = _event(db, _community(db))
    tag = db.execute(text("SELECT id FROM impact_tags WHERE slug = 'km-run'")).scalar_one()
    insert = "INSERT INTO event_impact_tags (event_id, tag_id, amount) VALUES (:e, :t, :a)"
    _reject(db, insert, {"e": e, "t": tag, "a": 0}, constraint="event_impact_tags_amount_check")
    _accept(db, insert, {"e": e, "t": tag, "a": 12.5})


def test_reactions_only_the_three_emojis_once_per_user(db):
    u = _user(db)
    e = _event(db, _community(db))
    insert = "INSERT INTO event_reactions (event_id, user_id, reaction) VALUES (:e, :u, :r)"
    _reject(db, insert, {"e": e, "u": u, "r": "thumbs"}, constraint="event_reactions_reaction_check")
    for r in ("party", "heart", "wow"):
        _accept(db, insert, {"e": e, "u": u, "r": r})
    _reject(db, insert, {"e": e, "u": u, "r": "heart"}, sqlstate=UNIQUE_VIOLATION)


def test_chat_parent_must_match_kind(db):
    c = _community(db)
    e = _event(db, c)
    check = "chats_parent_matches_kind"
    _reject(db, "INSERT INTO chats (kind, community_id) VALUES ('event', :c)", {"c": c}, constraint=check)
    _reject(db, "INSERT INTO chats (kind, event_id) VALUES ('direct', :e)", {"e": e}, constraint=check)
    _reject(db, "INSERT INTO chats (kind) VALUES ('direct')", constraint=check)
    _accept(db, "INSERT INTO chats (kind, direct_key) VALUES ('direct', 'a:b')")
    _reject(
        db,
        "INSERT INTO chats (kind, direct_key) VALUES ('direct', 'a:b')",
        sqlstate=UNIQUE_VIOLATION,
        constraint="chats_direct_key_key",
    )


def test_community_kind_and_unique_slug(db):
    insert = (
        "INSERT INTO communities (name, location, radius_m, kind, slug) "
        "VALUES ('c', ST_GeogFromText('POINT(11.5 48.1)'), 500, :k, :s)"
    )
    _reject(db, insert, {"k": "village", "s": None}, constraint="communities_kind_check")
    _accept(db, insert, {"k": "city", "s": "test-slug"})
    _reject(db, insert, {"k": "city", "s": "test-slug"}, sqlstate=UNIQUE_VIOLATION)


def test_second_chat_for_same_event_rejected(db):
    e = _event(db, _community(db))
    _accept(db, "INSERT INTO chats (kind, event_id) VALUES ('event', :e)", {"e": e})
    _reject(
        db,
        "INSERT INTO chats (kind, event_id) VALUES ('event', :e)",
        {"e": e},
        sqlstate=UNIQUE_VIOLATION,
        constraint="chats_event_id_key",
    )


def test_second_chat_for_same_community_rejected(db):
    c = _community(db)
    _accept(db, "INSERT INTO chats (kind, community_id) VALUES ('community', :c)", {"c": c})
    _reject(
        db,
        "INSERT INTO chats (kind, community_id) VALUES ('community', :c)",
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


def test_removed_columns_and_tables_are_gone(db):
    cols = {
        (r[0], r[1])
        for r in db.execute(
            text(
                "SELECT table_name, column_name FROM information_schema.columns "
                "WHERE table_schema = 'public'"
            )
        ).all()
    }
    tables = {t for t, _ in cols}
    assert ("events", "pictures") not in cols
    assert ("events", "direction") not in cols
    assert ("users", "location") not in cols
    assert ("photos", "news_id") not in cols
    assert "news" not in tables and "community_impact_tags" not in tables
    assert ("events", "kind") in cols


def test_deleting_user_keeps_their_content(db):
    u = _user(db)
    c = _community(db, user_id=u)
    e = _event(db, c, user_id=u)
    db.execute(text("INSERT INTO memberships (community_id, user_id) VALUES (:c, :u)"), {"c": c, "u": u})
    db.execute(
        text("INSERT INTO event_participants (event_id, user_id, role) VALUES (:e, :u, 'organizer')"),
        {"e": e, "u": u},
    )
    chat = db.execute(
        text("INSERT INTO chats (kind, event_id) VALUES ('event', :e) RETURNING id"), {"e": e}
    ).scalar_one()
    direct = db.execute(
        text("INSERT INTO chats (kind, direct_key) VALUES ('direct', 'x:y') RETURNING id")
    ).scalar_one()
    db.execute(text("INSERT INTO chat_members (chat_id, user_id) VALUES (:c, :u)"), {"c": direct, "u": u})
    db.execute(
        text("INSERT INTO event_reactions (event_id, user_id, reaction) VALUES (:e, :u, 'wow')"),
        {"e": e, "u": u},
    )
    msg = db.execute(
        text("INSERT INTO messages (chat_id, user_id, text) VALUES (:ch, :u, 'hi') RETURNING id"),
        {"ch": chat, "u": u},
    ).scalar_one()
    photo = db.execute(
        text(
            "INSERT INTO photos (event_id, uploaded_by, storage_key, content_type) "
            "VALUES (:e, :u, 'k', 'image/png') RETURNING id"
        ),
        {"e": e, "u": u},
    ).scalar_one()

    db.execute(text("DELETE FROM users WHERE id = :u"), {"u": u})

    assert db.execute(text("SELECT created_by FROM communities WHERE id = :i"), {"i": c}).one() == (None,)
    assert db.execute(text("SELECT created_by FROM events WHERE id = :i"), {"i": e}).one() == (None,)
    assert db.execute(text("SELECT user_id FROM messages WHERE id = :i"), {"i": msg}).one() == (None,)
    assert db.execute(text("SELECT uploaded_by FROM photos WHERE id = :i"), {"i": photo}).one() == (None,)
    assert db.execute(text("SELECT count(*) FROM memberships WHERE community_id = :c"), {"c": c}).scalar_one() == 0
    assert db.execute(text("SELECT count(*) FROM event_participants WHERE event_id = :e"), {"e": e}).scalar_one() == 0
    assert db.execute(text("SELECT count(*) FROM chat_members WHERE chat_id = :c"), {"c": direct}).scalar_one() == 0
    assert db.execute(text("SELECT count(*) FROM event_reactions WHERE event_id = :e"), {"e": e}).scalar_one() == 0
