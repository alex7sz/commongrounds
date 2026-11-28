import uuid

import pytest
from sqlalchemy import text

from app.core.auth import create_access_token
from app.modules.users.models import User


def _make_user(db, name):
    user = User(apple_sub=f"sub-{uuid.uuid4()}", name=name)
    db.add(user)
    db.flush()
    return user, {"Authorization": f"Bearer {create_access_token(user.id)}"}


@pytest.fixture
def auth(db):
    return _make_user(db, "Ada")


@pytest.fixture
def other(db):
    return _make_user(db, "Bob")


@pytest.fixture
def community(client, auth):
    resp = client.post(
        "/communities",
        json={"name": "Runners", "lat": 48.1, "lon": 11.5, "radius_m": 1000},
        headers=auth[1],
    )
    assert resp.status_code == 201, resp.text
    return resp.json()["id"]


def _join_community(client, community_id, headers):
    assert client.post(f"/communities/{community_id}/join", headers=headers).status_code == 204


def _create_event(client, community_id, headers, **body):
    body.setdefault("name", "Run")
    return client.post(f"/communities/{community_id}/events", json=body, headers=headers)


def _roles(db, event_id):
    rows = db.execute(
        text("SELECT user_id, role FROM event_participants WHERE event_id = :e"), {"e": event_id}
    )
    return {str(r[0]): r[1] for r in rows}


def test_member_can_create_event_and_is_organizer(client, db, auth, community):
    user, headers = auth
    resp = _create_event(
        client,
        community,
        headers,
        name="Morning run",
        description="5k",
        starts_at="2030-01-01T09:00:00+00:00",
        lat=48.1,
        lon=11.5,
        type="sport",
    )
    assert resp.status_code == 201, resp.text
    body = resp.json()
    assert body["name"] == "Morning run"
    assert body["status"] == "planned"
    assert body["type"] == "sport"
    assert body["lat"] == pytest.approx(48.1)
    assert body["lon"] == pytest.approx(11.5)
    assert _roles(db, body["id"]) == {str(user.id): "organizer"}


def test_non_member_create_event_403(client, community, other):
    resp = _create_event(client, community, other[1])
    assert resp.status_code == 403


def test_create_event_unknown_community_404_bad_id_422_no_token_401(client, auth):
    assert _create_event(client, str(uuid.uuid4()), auth[1]).status_code == 404
    assert _create_event(client, "nope", auth[1]).status_code == 422
    resp = client.post(f"/communities/{uuid.uuid4()}/events", json={"name": "x"})
    assert resp.status_code == 401


@pytest.mark.parametrize(
    "body",
    [
        {"name": ""},
        {"name": "x" * 201},
        {"name": "x", "description": "d" * 5001},
        {"name": "x", "type": "t" * 51},
        {"name": "x", "lat": 91, "lon": 0},
        {"name": "x", "lat": 0, "lon": 181},
        {"name": "x", "lat": 10},
        {"name": "x", "lon": 10},
        {"name": "x", "starts_at": "garbage"},
    ],
)
def test_create_event_validation_422(client, auth, community, body):
    resp = client.post(f"/communities/{community}/events", json=body, headers=auth[1])
    assert resp.status_code == 422


def test_event_without_date_sorts_last(client, auth, community):
    _, headers = auth
    _create_event(client, community, headers, name="undated")
    _create_event(client, community, headers, name="late", starts_at="2031-01-01T00:00:00+00:00")
    _create_event(client, community, headers, name="early", starts_at="2030-01-01T00:00:00+00:00")
    resp = client.get(f"/communities/{community}/events", headers=headers)
    assert resp.status_code == 200
    assert [e["name"] for e in resp.json()] == ["early", "late", "undated"]


def test_list_events_unknown_community_404(client, auth):
    assert client.get(f"/communities/{uuid.uuid4()}/events", headers=auth[1]).status_code == 404


def test_join_twice_idempotent(client, db, auth, other, community):
    _join_community(client, community, other[1])
    event_id = _create_event(client, community, auth[1]).json()["id"]
    for _ in range(2):
        assert client.post(f"/events/{event_id}/join", headers=other[1]).status_code == 204
    roles = _roles(db, event_id)
    assert roles[str(other[0].id)] == "participant"
    assert len(roles) == 2
    # the organizer joining again must not change their role
    assert client.post(f"/events/{event_id}/join", headers=auth[1]).status_code == 204
    assert _roles(db, event_id)[str(auth[0].id)] == "organizer"


def test_non_member_join_403(client, auth, other, community):
    event_id = _create_event(client, community, auth[1]).json()["id"]
    assert client.post(f"/events/{event_id}/join", headers=other[1]).status_code == 403


def test_join_leave_unknown_bad_id_and_no_token(client, auth):
    assert client.post(f"/events/{uuid.uuid4()}/join", headers=auth[1]).status_code == 404
    assert client.post(f"/events/{uuid.uuid4()}/leave", headers=auth[1]).status_code == 404
    assert client.post("/events/nope/join", headers=auth[1]).status_code == 422
    assert client.post(f"/events/{uuid.uuid4()}/join").status_code == 401


def test_leave_idempotent_and_non_participant_204(client, db, auth, other, community):
    _join_community(client, community, other[1])
    event_id = _create_event(client, community, auth[1]).json()["id"]
    assert client.post(f"/events/{event_id}/leave", headers=other[1]).status_code == 204
    client.post(f"/events/{event_id}/join", headers=other[1])
    for _ in range(2):
        assert client.post(f"/events/{event_id}/leave", headers=other[1]).status_code == 204
    assert str(other[0].id) not in _roles(db, event_id)


def test_organizer_cannot_leave_409(client, db, auth, community):
    event_id = _create_event(client, community, auth[1]).json()["id"]
    assert client.post(f"/events/{event_id}/leave", headers=auth[1]).status_code == 409
    assert str(auth[0].id) in _roles(db, event_id)


def test_only_organizer_changes_status(client, auth, other, community):
    _join_community(client, community, other[1])
    event_id = _create_event(client, community, auth[1]).json()["id"]
    client.post(f"/events/{event_id}/join", headers=other[1])
    url = f"/events/{event_id}/status"
    assert client.patch(url, json={"status": "cancelled"}, headers=other[1]).status_code == 403
    resp = client.patch(url, json={"status": "cancelled"}, headers=auth[1])
    assert resp.status_code == 200
    assert resp.json()["status"] == "cancelled"
    listed = client.get(f"/communities/{community}/events", headers=auth[1]).json()
    assert listed[0]["status"] == "cancelled"


def test_status_unknown_404_bad_id_422_no_token_401(client, auth):
    url = f"/events/{uuid.uuid4()}/status"
    assert client.patch(url, json={"status": "took_place"}, headers=auth[1]).status_code == 404
    assert client.patch(url, json={"status": "took_place"}).status_code == 401
    bad = client.patch("/events/nope/status", json={"status": "planned"}, headers=auth[1])
    assert bad.status_code == 422


def test_invalid_status_422(client, auth, community):
    event_id = _create_event(client, community, auth[1]).json()["id"]
    resp = client.patch(f"/events/{event_id}/status", json={"status": "bogus"}, headers=auth[1])
    assert resp.status_code == 422
