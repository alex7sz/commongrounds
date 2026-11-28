import uuid

import pytest
from sqlalchemy import text

from app.core.auth import create_access_token
from app.modules.users.models import User

MUNICH = (48.1351, 11.5820)
AUGSBURG = (48.3705, 10.8978)
BERLIN = (52.5200, 13.4050)


def _make_user(db, name):
    user = User(apple_sub=f"sub-{uuid.uuid4()}", name=name)
    db.add(user)
    db.flush()
    return user, {"Authorization": f"Bearer {create_access_token(user.id)}"}


@pytest.fixture
def auth(db):
    return _make_user(db, "Ada")


def _create(client, headers, name, point, radius_m=1000):
    resp = client.post(
        "/communities",
        json={"name": name, "lat": point[0], "lon": point[1], "radius_m": radius_m},
        headers=headers,
    )
    assert resp.status_code in (200, 201), resp.text
    return resp.json()


def _member_ids(db, community_id):
    rows = db.execute(
        text("SELECT user_id FROM memberships WHERE community_id = :c"), {"c": community_id}
    )
    return [r[0] for r in rows]


def test_create_makes_creator_member(client, db, auth):
    user, headers = auth
    body = _create(client, headers, "Munich Runners", MUNICH)
    assert body["name"] == "Munich Runners"
    assert body["id"]
    assert [str(i) for i in _member_ids(db, body["id"])] == [str(user.id)]
    detail = client.get(f"/communities/{body['id']}", headers=headers)
    assert detail.status_code == 200
    assert detail.json()["member_count"] == 1


def test_nearby_orders_by_distance_and_excludes_far(client, auth):
    _, headers = auth
    created = {
        _create(client, headers, "Berlin", BERLIN)["id"],
        _create(client, headers, "Augsburg", AUGSBURG)["id"],
        _create(client, headers, "Munich", MUNICH)["id"],
    }
    resp = client.get(
        "/communities/nearby",
        params={"lat": MUNICH[0], "lon": MUNICH[1], "max_km": 100},
        headers=headers,
    )
    assert resp.status_code == 200
    # other communities may already exist in the database; only look at the ones created here
    items = [i for i in resp.json() if i["id"] in created]
    assert [i["name"] for i in items] == ["Munich", "Augsburg"]
    assert items[0]["distance_km"] == 0
    assert 55 < items[1]["distance_km"] < 70
    assert round(items[1]["distance_km"], 2) == items[1]["distance_km"]
    assert items[0]["member_count"] == 1


def test_creator_is_admin_and_joiner_is_member(client, db, auth):
    user, headers = auth
    other, other_headers = _make_user(db, "Bob")
    community = _create(client, headers, "Munich", MUNICH)
    assert client.post(f"/communities/{community['id']}/join", headers=other_headers).status_code == 204
    rows = db.execute(
        text("SELECT user_id, role FROM memberships WHERE community_id = :c"), {"c": community["id"]}
    )
    assert {str(r[0]): r[1] for r in rows} == {str(user.id): "admin", str(other.id): "member"}


@pytest.mark.parametrize(
    "params",
    [
        {"lat": 91, "lon": 11},
        {"lat": 48, "lon": 181},
        {"lat": 48, "lon": 11, "max_km": 0},
    ],
)
def test_nearby_rejects_invalid_coordinates_with_422(client, auth, params):
    _, headers = auth
    resp = client.get("/communities/nearby", params=params, headers=headers)
    assert resp.status_code == 422


def test_create_rejects_invalid_input_with_422(client, auth):
    _, headers = auth
    for body in (
        {"name": "x", "lat": 95, "lon": 0, "radius_m": 10},
        {"name": "x", "lat": 0, "lon": 0, "radius_m": 0},
    ):
        assert client.post("/communities", json=body, headers=headers).status_code == 422


@pytest.mark.parametrize("radius_m", [100_001, 2_147_483_648])
def test_create_rejects_huge_radius_with_422(client, auth, radius_m):
    _, headers = auth
    body = {"name": "x", "lat": 0, "lon": 0, "radius_m": radius_m}
    assert client.post("/communities", json=body, headers=headers).status_code == 422


def test_join_twice_is_idempotent(client, db, auth):
    _, headers = auth
    _, other_headers = _make_user(db, "Bob")
    community = _create(client, headers, "Munich", MUNICH)
    for _ in range(2):
        resp = client.post(f"/communities/{community['id']}/join", headers=other_headers)
        assert resp.status_code == 204
    assert len(_member_ids(db, community["id"])) == 2


def test_leave_when_not_member_is_204(client, db, auth):
    _, headers = auth
    _, other_headers = _make_user(db, "Bob")
    community = _create(client, headers, "Munich", MUNICH)
    assert client.post(f"/communities/{community['id']}/leave", headers=other_headers).status_code == 204
    # the only admin may not leave (see test_community_admin.py); they delete the community instead
    assert client.post(f"/communities/{community['id']}/leave", headers=headers).status_code == 409
    assert len(_member_ids(db, community["id"])) == 1


def test_join_unknown_community_404(client, auth):
    _, headers = auth
    assert client.post(f"/communities/{uuid.uuid4()}/join", headers=headers).status_code == 404
    assert client.get(f"/communities/{uuid.uuid4()}", headers=headers).status_code == 404


def test_malformed_id_is_422(client, auth):
    _, headers = auth
    assert client.get("/communities/not-a-uuid", headers=headers).status_code == 422
    assert client.post("/communities/not-a-uuid/join", headers=headers).status_code == 422


def test_endpoints_require_auth(client):
    cid = uuid.uuid4()
    calls = [
        client.post("/communities", json={"name": "x", "lat": 0, "lon": 0, "radius_m": 1}),
        client.get("/communities/nearby", params={"lat": 0, "lon": 0}),
        client.get(f"/communities/{cid}"),
        client.post(f"/communities/{cid}/join"),
        client.post(f"/communities/{cid}/leave"),
    ]
    assert [c.status_code for c in calls] == [401] * 5


def test_community_kind_membership_and_my_communities(client, db):
    from tests.helpers import join, make_community, make_user

    ada, ada_h = make_user(db, "Ada")
    bob, bob_h = make_user(db, "Bob")
    created = make_community(client, ada_h, name="Runners", kind="interest")
    assert (created["kind"], created["slug"], created["role"], created["is_member"]) == ("interest", None, "admin", True)
    assert created["chat_id"] is not None
    assert (created["posted_event_count"], created["impact"]) == (0, [])

    assert client.get(f"/communities/{created['id']}", headers=bob_h).json()["is_member"] is False
    assert client.get("/me/communities", headers=bob_h).json() == []
    join(client, created["id"], bob_h)
    [mine] = client.get("/me/communities", headers=bob_h).json()
    assert (mine["id"], mine["role"], mine["member_count"]) == (created["id"], "member", 2)
    nearby = client.get("/communities/nearby?lat=48.196&lon=11.61&max_km=1", headers=bob_h).json()
    assert [c["is_member"] for c in nearby if c["id"] == created["id"]] == [True]
    assert client.post("/communities", json={"name": "x", "kind": "village", "lat": 1, "lon": 1, "radius_m": 5},
                       headers=ada_h).status_code == 422
