import uuid

import pytest
from sqlalchemy import text

from tests.helpers import join, make_community, make_user

SQUARE = {
    "type": "Polygon",
    "coordinates": [[[11.6, 48.2], [11.7, 48.2], [11.7, 48.3], [11.6, 48.3], [11.6, 48.2]]],
}


@pytest.fixture
def setup(client, db):
    ada, ada_h = make_user(db, "Ada")
    bob, bob_h = make_user(db, "Bob")
    community = make_community(client, ada_h, name="Runners", kind="interest")
    join(client, community["id"], bob_h)
    return ada, ada_h, bob, bob_h, community


def test_create_with_boundary_roundtrips(client, db):
    _, h = make_user(db)
    # Away from the seeded neighborhoods, which would count as duplicates.
    c = make_community(client, h, name="Schwabing", kind="neighborhood", boundary=SQUARE, lat=47.5, lon=10.3)
    assert c["boundary"] == SQUARE
    assert client.get(f"/communities/{c['id']}", headers=h).json()["boundary"] == SQUARE
    assert make_community(client, h, name="Club", kind="interest")["boundary"] is None


@pytest.mark.parametrize(
    "boundary",
    [
        {"type": "Point", "coordinates": [1, 2]},
        {"type": "Polygon", "coordinates": []},
        {"type": "Polygon", "coordinates": [[[200, 0], [1, 1], [2, 2], [200, 0]]]},
        {"type": "Polygon", "coordinates": [[[0, 0]] * 5001]},
    ],
)
def test_create_rejects_bad_boundary(client, db, boundary):
    _, h = make_user(db)
    body = {"name": "x", "lat": 1, "lon": 1, "radius_m": 5, "kind": "city", "boundary": boundary}
    assert client.post("/communities", json=body, headers=h).status_code == 422


def test_admin_can_edit_and_member_cannot(client, setup):
    _, ada_h, _, bob_h, c = setup
    url = f"/communities/{c['id']}"
    assert client.patch(url, json={"name": "New"}, headers=bob_h).status_code == 403
    r = client.patch(url, json={"name": "New", "lat": 48.3, "lon": 11.7, "radius_m": 900}, headers=ada_h)
    assert r.status_code == 200
    body = r.json()
    assert (body["name"], body["lat"], body["lon"], body["radius_m"]) == ("New", 48.3, 11.7, 900)
    assert body["description"] is None and body["kind"] == "interest"  # untouched


def test_patch_boundary_set_and_cleared(client, setup):
    _, ada_h, _, _, c = setup
    url = f"/communities/{c['id']}"
    assert client.patch(url, json={"boundary": SQUARE}, headers=ada_h).json()["boundary"] == SQUARE
    assert client.patch(url, json={"name": "Z"}, headers=ada_h).json()["boundary"] == SQUARE  # omitted = kept
    assert client.patch(url, json={"boundary": None}, headers=ada_h).json()["boundary"] is None


def test_patch_rejects_blank_name_and_bad_radius(client, setup):
    _, ada_h, _, _, c = setup
    url = f"/communities/{c['id']}"
    assert client.patch(url, json={"name": ""}, headers=ada_h).status_code == 422
    assert client.patch(url, json={"radius_m": 0}, headers=ada_h).status_code == 422
    assert client.patch(url, json={"lat": 91}, headers=ada_h).status_code == 422


def test_seeded_community_blocks_location_edit_and_delete(client, db, setup):
    _, ada_h, _, _, c = setup
    db.execute(text("UPDATE communities SET slug = :s WHERE id = :i"), {"s": f"seed-{uuid.uuid4()}", "i": c["id"]})
    url = f"/communities/{c['id']}"
    assert client.patch(url, json={"lat": 48.0}, headers=ada_h).status_code == 403
    assert client.patch(url, json={"radius_m": 5}, headers=ada_h).status_code == 403
    assert client.patch(url, json={"name": "Renamed"}, headers=ada_h).status_code == 200
    assert client.delete(url, headers=ada_h).status_code == 403


def test_delete_requires_admin_and_cascades(client, db, setup):
    _, ada_h, _, bob_h, c = setup
    url = f"/communities/{c['id']}"
    assert client.delete(url, headers=bob_h).status_code == 403
    assert client.delete(url, headers=ada_h).status_code == 204
    assert client.get(url, headers=ada_h).status_code == 404
    for table, col in (("memberships", "community_id"), ("chats", "community_id")):
        n = db.execute(text(f"SELECT count(*) FROM {table} WHERE {col} = :c"), {"c": c["id"]}).scalar_one()
        assert n == 0


def test_unknown_community_404_for_admin_endpoints(client, db):
    _, h = make_user(db)
    i = uuid.uuid4()
    assert client.patch(f"/communities/{i}", json={"name": "x"}, headers=h).status_code == 404
    assert client.delete(f"/communities/{i}", headers=h).status_code == 404
    assert client.get(f"/communities/{i}/members", headers=h).status_code == 404


def test_members_list_admins_first_without_email(client, setup):
    ada, ada_h, bob, bob_h, c = setup
    r = client.get(f"/communities/{c['id']}/members", headers=bob_h)
    assert r.status_code == 200
    rows = r.json()
    assert [(m["name"], m["role"]) for m in rows] == [("Ada", "admin"), ("Bob", "member")]
    assert set(rows[0]) == {"user_id", "name", "photo_url", "role", "joined_at"}


def test_members_list_requires_membership(client, db, setup):
    _, _, _, _, c = setup
    _, outsider_h = make_user(db, "Eve")
    assert client.get(f"/communities/{c['id']}/members", headers=outsider_h).status_code == 403


def test_promote_demote_and_last_admin_rule(client, setup):
    ada, ada_h, bob, bob_h, c = setup
    base = f"/communities/{c['id']}/members"
    assert client.patch(f"{base}/{ada.id}", json={"role": "member"}, headers=bob_h).status_code == 403
    # sole admin cannot demote themselves
    assert client.patch(f"{base}/{ada.id}", json={"role": "member"}, headers=ada_h).status_code == 409
    assert client.patch(f"{base}/{bob.id}", json={"role": "admin"}, headers=ada_h).status_code == 200
    # now two admins: Ada may demote herself
    assert client.patch(f"{base}/{ada.id}", json={"role": "member"}, headers=ada_h).status_code == 200
    assert client.patch(f"{base}/{ada.id}", json={"role": "bogus"}, headers=bob_h).status_code == 422
    assert client.patch(f"{base}/{uuid.uuid4()}", json={"role": "admin"}, headers=bob_h).status_code == 404


def test_remove_member_and_last_admin_rule(client, setup):
    ada, ada_h, bob, bob_h, c = setup
    base = f"/communities/{c['id']}/members"
    assert client.delete(f"{base}/{ada.id}", headers=bob_h).status_code == 403
    assert client.delete(f"{base}/{ada.id}", headers=ada_h).status_code == 409
    assert client.delete(f"{base}/{bob.id}", headers=ada_h).status_code == 204
    assert client.get(f"/communities/{c['id']}", headers=ada_h).json()["member_count"] == 1
    assert client.delete(f"{base}/{bob.id}", headers=ada_h).status_code == 404


def test_last_admin_cannot_leave_even_alone(client, db):
    ada, ada_h = make_user(db, "Ada")
    c = make_community(client, ada_h, name="Solo", kind="interest")
    assert client.post(f"/communities/{c['id']}/leave", headers=ada_h).status_code == 409
    bob, bob_h = make_user(db, "Bob")
    join(client, c["id"], bob_h)
    assert client.post(f"/communities/{c['id']}/leave", headers=bob_h).status_code == 204  # plain member may leave
    assert client.post(f"/communities/{c['id']}/leave", headers=ada_h).status_code == 409


def test_admin_endpoints_require_auth(client):
    i = uuid.uuid4()
    calls = [
        client.patch(f"/communities/{i}", json={"name": "x"}),
        client.delete(f"/communities/{i}"),
        client.get(f"/communities/{i}/members"),
        client.patch(f"/communities/{i}/members/{i}", json={"role": "admin"}),
        client.delete(f"/communities/{i}/members/{i}"),
    ]
    assert [c.status_code for c in calls] == [401] * 5
