from pathlib import Path

from sqlalchemy import text

SEED = Path(__file__).resolve().parents[2] / "db" / "seed" / "dev.sql"
SEED_ID = "'5eed0000-%'"


def _snapshot(db):
    def one(sql):
        return db.execute(text(sql)).scalar_one()

    def rows(sql):
        return [tuple(r) for r in db.execute(text(sql))]

    return {
        "users": one("SELECT count(*) FROM users WHERE apple_sub LIKE 'seed-user-%'"),
        "communities": one(f"SELECT count(*) FROM communities WHERE id::text LIKE {SEED_ID}"),
        "slugs": one(f"SELECT count(*) FROM communities WHERE id::text LIKE {SEED_ID} AND slug IS NOT NULL"),
        "kinds": rows(
            f"SELECT kind, count(*) FROM communities WHERE id::text LIKE {SEED_ID} GROUP BY kind ORDER BY kind"
        ),
        "memberships": one(f"SELECT count(*) FROM memberships WHERE community_id::text LIKE {SEED_ID}"),
        "admins_are_creators": one(
            f"SELECT count(*) FROM memberships m JOIN communities c ON c.id = m.community_id "
            f"WHERE c.id::text LIKE {SEED_ID} AND m.role = 'admin' AND m.user_id IS DISTINCT FROM c.created_by"
        ),
        "posts": rows(
            f"SELECT kind, status, count(*) FROM events WHERE id::text LIKE {SEED_ID} "
            "GROUP BY kind, status ORDER BY kind, status"
        ),
        "posted": one(f"SELECT count(*) FROM events WHERE id::text LIKE {SEED_ID} AND posted_at IS NOT NULL"),
        "reminders": one(f"SELECT count(*) FROM events WHERE id::text LIKE {SEED_ID} AND reminder_at IS NOT NULL"),
        "impacts": rows(
            f"SELECT t.slug, i.amount FROM event_impact_tags i JOIN impact_tags t ON t.id = i.tag_id "
            f"WHERE i.event_id::text LIKE {SEED_ID} ORDER BY t.slug"
        ),
        "posts_without_organizer": one(
            f"SELECT count(*) FROM events e WHERE e.id::text LIKE {SEED_ID} AND NOT EXISTS ("
            "SELECT 1 FROM event_participants p WHERE p.event_id = e.id AND p.role = 'organizer' "
            "AND p.user_id = e.created_by)"
        ),
        "participants": one(f"SELECT count(*) FROM event_participants WHERE event_id::text LIKE {SEED_ID}"),
        "reactions": one(f"SELECT count(*) FROM event_reactions WHERE event_id::text LIKE {SEED_ID}"),
        "chats": rows(f"SELECT kind, count(*) FROM chats WHERE id::text LIKE {SEED_ID} GROUP BY kind ORDER BY kind"),
        "messages": one(f"SELECT count(*) FROM messages WHERE id::text LIKE {SEED_ID}"),
    }


def test_seed_loads_and_is_idempotent(db):
    sql = SEED.read_text()
    connection = db.connection()

    connection.exec_driver_sql(sql)
    first = _snapshot(db)
    connection.exec_driver_sql(sql)
    second = _snapshot(db)

    assert first == second
    assert first["users"] == 10
    assert first["reminders"] == 1
    assert first["communities"] == 35
    assert first["slugs"] == 35
    assert first["kinds"] == [("city", 4), ("interest", 5), ("neighborhood", 26)]
    assert first["admins_are_creators"] == 0
    assert first["posts"] == [
        ("event", "planned", 6),
        ("event", "took_place", 5),
        ("need", "open", 5),
        ("offer", "open", 9),
    ]
    assert first["posted"] == 4
    assert first["impacts"] == [("donations", 120), ("km-run", 630), ("litter-bags", 14)]
    assert first["posts_without_organizer"] == 0
    assert first["reactions"] == 10
    assert first["chats"] == [("community", 35), ("event", 25)]
    assert first["messages"] == 15


def test_seed_community_slugs_match_the_app_outlines(db):
    """The app draws outlines by slug (ios/CommonGrounds/Mock/*Boundaries.swift)."""
    db.connection().exec_driver_sql(SEED.read_text())
    slugs = {r[0] for r in db.execute(text(f"SELECT slug FROM communities WHERE id::text LIKE {SEED_ID}"))}
    mock = Path(__file__).resolve().parents[2] / "ios" / "CommonGrounds" / "Mock"
    outlines = (mock / "CityBoundaries.swift").read_text() + (mock / "DistrictBoundaries.swift").read_text()
    missing = {s for s in ("munich", "garching", "maxvorstadt", "schwabing", "laim") if f'"{s}"' not in outlines}
    assert not missing
    assert {"munich", "freimann", "running", "maxvorstadt"} <= slugs
