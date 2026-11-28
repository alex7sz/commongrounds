from pathlib import Path

from sqlalchemy import text

V3 = Path(__file__).resolve().parents[2] / "db" / "migrations" / "V3__creator_is_admin.sql"


def _roles(db, community_id):
    return dict(
        db.execute(
            text("SELECT user_id, role FROM memberships WHERE community_id = :c"), {"c": community_id}
        ).all()
    )


def test_v3_makes_only_creators_admin_and_is_rerunnable(db):
    creator = db.execute(text("INSERT INTO users (apple_sub) VALUES ('v3-creator') RETURNING id")).scalar_one()
    other = db.execute(text("INSERT INTO users (apple_sub) VALUES ('v3-other') RETURNING id")).scalar_one()
    community = db.execute(
        text(
            "INSERT INTO communities (name, location, radius_m, created_by) "
            "VALUES ('c', ST_GeogFromText('POINT(11.5 48.1)'), 500, :u) RETURNING id"
        ),
        {"u": creator},
    ).scalar_one()
    for uid in (creator, other):
        db.execute(
            text("INSERT INTO memberships (community_id, user_id, role) VALUES (:c, :u, 'member')"),
            {"c": community, "u": uid},
        )

    sql = V3.read_text()
    db.connection().exec_driver_sql(sql)
    assert _roles(db, community) == {creator: "admin", other: "member"}

    db.connection().exec_driver_sql(sql)
    assert _roles(db, community) == {creator: "admin", other: "member"}
