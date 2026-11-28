from pathlib import Path

from sqlalchemy import text

SEED = Path(__file__).resolve().parents[2] / "db" / "seed" / "dev.sql"
SEED_ID = "'5eed0000-%'"
SEED_USER = "user_id::text LIKE '5eed0000-%'"
SKILL_POST = "5eed0000-0000-4000-8000-000000000202"


def _snapshot(db):
    def one(sql):
        return db.execute(text(sql)).scalar_one()

    def rows(sql):
        return [tuple(r) for r in db.execute(text(sql))]

    return {
        "users": one("SELECT count(*) FROM users WHERE apple_sub LIKE 'seed-user-%'"),
        "communities": one(f"SELECT count(*) FROM communities WHERE id::text LIKE {SEED_ID}"),
        "memberships": one(f"SELECT count(*) FROM memberships WHERE community_id::text LIKE {SEED_ID} AND {SEED_USER}"),
        "admins": one(
            f"SELECT count(*) FROM memberships m JOIN communities c ON c.id = m.community_id "
            f"WHERE c.id::text LIKE {SEED_ID} AND m.role = 'admin' AND m.user_id = c.created_by AND m.user_id::text LIKE '5eed0000-%'"
        ),
        "news": one(f"SELECT count(*) FROM news WHERE id::text LIKE {SEED_ID}"),
        "posts": one(f"SELECT count(*) FROM events WHERE id::text LIKE {SEED_ID}"),
        "combos": rows(
            f"SELECT kind, direction, count(*) FROM events WHERE id::text LIKE {SEED_ID} "
            "GROUP BY kind, direction ORDER BY kind, direction NULLS FIRST"
        ),
        "untagged_communities": one(
            f"SELECT count(*) FROM communities c WHERE c.id::text LIKE {SEED_ID} AND NOT EXISTS "
            "(SELECT 1 FROM community_impact_tags t WHERE t.community_id = c.id)"
        ),
        "community_tags": one(f"SELECT count(*) FROM community_impact_tags WHERE community_id::text LIKE {SEED_ID}"),
        "post_tags": one(f"SELECT count(*) FROM event_impact_tags WHERE event_id::text LIKE {SEED_ID}"),
        "participants": rows(
            "SELECT status, count(*) FROM event_participants "
            f"WHERE event_id = '{SKILL_POST}' AND role = 'participant' AND {SEED_USER} "
            "GROUP BY status ORDER BY status"
        ),
        "organizers": one(
            "SELECT count(*) FROM event_participants ep JOIN events e ON e.id = ep.event_id "
            f"WHERE e.id::text LIKE {SEED_ID} AND ep.role = 'organizer' AND ep.status = 'accepted' "
            "AND ep.user_id = e.created_by"
        ),
        "seed_participants": one(
            f"SELECT count(*) FROM event_participants WHERE event_id::text LIKE {SEED_ID} AND {SEED_USER}"
        ),
    }


def test_seed_loads_and_is_idempotent(db):
    sql = SEED.read_text()
    connection = db.connection()

    connection.exec_driver_sql(sql)
    first = _snapshot(db)
    connection.exec_driver_sql(sql)
    second = _snapshot(db)

    assert first == second
    assert first["users"] == 3
    assert first["communities"] == 4
    assert first["posts"] == 12
    assert first["news"] == 2
    assert first["memberships"] == 9
    assert first["admins"] == 4
    assert first["combos"] == [
        ("event", None, 4),
        ("resource", "offer", 2),
        ("resource", "request", 2),
        ("skill", "offer", 2),
        ("skill", "request", 2),
    ]
    assert first["untagged_communities"] == 0
    assert first["community_tags"] >= 4
    assert first["post_tags"] >= 12
    assert first["organizers"] == 12
    assert first["seed_participants"] == 15
    assert first["participants"] == [("accepted", 1), ("pending", 1)]
