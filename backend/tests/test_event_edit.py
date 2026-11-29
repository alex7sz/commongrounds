"""Editing a planned event (PATCH /events/{id})."""
import pytest

from tests.helpers import join, make_community, make_post, make_user


@pytest.fixture
def setup(client, db):
    organizer = make_user(db, "Ada")
    member = make_user(db, "Bob")
    third = make_user(db, "Cy")
    community = make_community(client, organizer[1])
    for _, headers in (member, third):
        join(client, community["id"], headers)
    return organizer[1], member[1], third[1], community["id"]


def _join_event(client, event_id, headers):
    assert client.post(f"/events/{event_id}/join", headers=headers).status_code == 204


def test_organizer_can_edit_planned_event(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org, capacity=5)
    resp = client.patch(
        f"/events/{event['id']}",
        json={"name": "Evening run", "place": "Isar bridge", "capacity": 8, "lat": 48.1, "lon": 11.5},
        headers=org,
    )
    assert resp.status_code == 200, resp.text
    body = resp.json()
    assert (body["name"], body["place"], body["capacity"]) == ("Evening run", "Isar bridge", 8)
    assert (body["lat"], body["lon"]) == (48.1, 11.5)


def test_edit_only_changes_the_given_fields(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org, description="Bring water", capacity=5)
    body = client.patch(f"/events/{event['id']}", json={"name": "Renamed"}, headers=org).json()
    assert (body["name"], body["description"], body["capacity"]) == ("Renamed", "Bring water", 5)


def test_edit_can_clear_capacity_with_explicit_null(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org, capacity=5)
    resp = client.patch(f"/events/{event['id']}", json={"capacity": None}, headers=org)
    assert resp.status_code == 200
    assert resp.json()["capacity"] is None


def test_edit_requires_organizer(client, setup):
    org, member, _, cid = setup
    event = make_post(client, cid, org)
    _join_event(client, event["id"], member)
    resp = client.patch(f"/events/{event['id']}", json={"name": "Hijacked"}, headers=member)
    assert resp.status_code == 403


def test_edit_rejects_capacity_below_joined(client, setup):
    org, member, third, cid = setup
    event = make_post(client, cid, org, capacity=3)
    _join_event(client, event["id"], member)
    _join_event(client, event["id"], third)
    resp = client.patch(f"/events/{event['id']}", json={"capacity": 1}, headers=org)
    assert resp.status_code == 422
    assert client.get(f"/events/{event['id']}", headers=org).json()["capacity"] == 3
    assert client.patch(f"/events/{event['id']}", json={"capacity": 2}, headers=org).status_code == 200


def test_edit_rejects_event_that_is_not_planned(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org)
    client.patch(f"/events/{event['id']}/status", json={"status": "took_place"}, headers=org)
    resp = client.patch(f"/events/{event['id']}", json={"name": "Too late"}, headers=org)
    assert resp.status_code == 409


def test_edit_rejects_needs_and_offers(client, setup):
    org, _, _, cid = setup
    need = make_post(client, cid, org, kind="need", name="Winter coats")
    assert client.patch(f"/events/{need['id']}", json={"name": "x"}, headers=org).status_code == 409


def test_edit_requires_lat_and_lon_together(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org)
    assert client.patch(f"/events/{event['id']}", json={"lat": 48.1}, headers=org).status_code == 422


def test_edit_rejects_empty_name_and_unknown_event(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org)
    assert client.patch(f"/events/{event['id']}", json={"name": ""}, headers=org).status_code == 422
    missing = "00000000-0000-4000-8000-000000000000"
    assert client.patch(f"/events/{missing}", json={"name": "x"}, headers=org).status_code == 404


# --- editing a news post after it was posted ----------------------------------------------------


def _posted_event(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org)
    client.patch(f"/events/{event['id']}/status", json={"status": "took_place"}, headers=org)
    body = {"caption": "9 bags", "story": "Thanks!", "impacts": [{"tag": "litter-bags", "amount": 9}]}
    assert client.post(f"/events/{event['id']}/post", json=body, headers=org).status_code == 200
    return event["id"]


def test_organizer_can_edit_the_news_post(client, setup):
    org = setup[0]
    event_id = _posted_event(client, setup)
    before = client.get(f"/events/{event_id}", headers=org).json()["posted_at"]
    resp = client.patch(
        f"/events/{event_id}/post",
        json={"caption": "12 bags", "story": "Even more!", "impacts": [{"tag": "litter-bags", "amount": 12}]},
        headers=org,
    )
    assert resp.status_code == 200, resp.text
    body = resp.json()
    assert (body["caption"], body["story"]) == ("12 bags", "Even more!")
    assert [(i["slug"], i["amount"]) for i in body["impacts"]] == [("litter-bags", 12.0)]
    assert body["posted_at"] == before  # keeps its place in the feed


def test_editing_the_post_can_remove_the_impact_and_story(client, setup):
    org = setup[0]
    event_id = _posted_event(client, setup)
    body = client.patch(
        f"/events/{event_id}/post", json={"caption": "x", "story": None, "impacts": []}, headers=org
    ).json()
    assert body["impacts"] == [] and body["story"] is None


def test_edit_post_requires_organizer_and_a_posted_event(client, setup):
    org, member, _, cid = setup
    event_id = _posted_event(client, setup)
    assert client.patch(f"/events/{event_id}/post", json={"caption": "x"}, headers=member).status_code == 403
    planned = make_post(client, cid, org)
    assert client.patch(f"/events/{planned['id']}/post", json={"caption": "x"}, headers=org).status_code == 409


def test_edit_post_rejects_unknown_impact_tag_and_keeps_the_post(client, setup):
    org = setup[0]
    event_id = _posted_event(client, setup)
    resp = client.patch(
        f"/events/{event_id}/post", json={"caption": "x", "impacts": [{"tag": "nope", "amount": 1}]}, headers=org
    )
    assert resp.status_code == 422
    assert client.get(f"/events/{event_id}", headers=org).json()["caption"] == "9 bags"
