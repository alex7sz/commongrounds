"""The organizer's "call for people" reminder and how it shows up in the newsfeed."""
from datetime import datetime, timedelta, timezone

import pytest
from sqlalchemy import text

from tests.helpers import join, make_community, make_post, make_user


def _future(days=3):
    return (datetime.now(timezone.utc) + timedelta(days=days)).isoformat()


@pytest.fixture
def setup(client, db):
    organizer = make_user(db, "Ada")
    member = make_user(db, "Bob")
    outsider = make_user(db, "Out")
    community = make_community(client, organizer[1])
    join(client, community["id"], member[1])
    return organizer[1], member[1], outsider[1], community["id"]


def _remind(client, event_id, headers, **body):
    return client.post(f"/events/{event_id}/reminder", json=body, headers=headers)


def _news_ids(client, headers):
    return [e["id"] for e in client.get("/news", headers=headers).json()]


def _sql(db, statement, **params):
    db.execute(text(statement), params)


def test_reminder_sets_fields_and_spots_left(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org, capacity=5, starts_at=_future())
    resp = _remind(client, event["id"], org, message="Come join us!")
    assert resp.status_code == 200, resp.text
    body = resp.json()
    assert body["reminder_message"] == "Come join us!"
    assert body["reminder_at"] is not None
    assert body["spots_left"] == 5


def test_spots_left_is_null_without_capacity_and_counts_joined(client, setup):
    org, member, _, cid = setup
    unlimited = make_post(client, cid, org)
    assert unlimited["spots_left"] is None
    event = make_post(client, cid, org, capacity=3)
    client.post(f"/events/{event['id']}/join", headers=member)
    assert client.get(f"/events/{event['id']}", headers=org).json()["spots_left"] == 2


def test_reminder_requires_organizer(client, setup):
    org, member, _, cid = setup
    event = make_post(client, cid, org, capacity=5)
    client.post(f"/events/{event['id']}/join", headers=member)
    assert _remind(client, event["id"], member).status_code == 403


def test_reminder_rejects_full_event(client, setup):
    org, member, _, cid = setup
    event = make_post(client, cid, org, capacity=1)
    client.post(f"/events/{event['id']}/join", headers=member)
    assert _remind(client, event["id"], org).status_code == 409


def test_reminder_rejects_past_cancelled_and_non_event(client, setup):
    org, _, _, cid = setup
    past = make_post(client, cid, org, starts_at=(datetime.now(timezone.utc) - timedelta(days=1)).isoformat())
    assert _remind(client, past["id"], org).status_code == 409
    cancelled = make_post(client, cid, org)
    client.patch(f"/events/{cancelled['id']}/status", json={"status": "cancelled"}, headers=org)
    assert _remind(client, cancelled["id"], org).status_code == 409
    offer = make_post(client, cid, org, kind="offer", name="Coats")
    assert _remind(client, offer["id"], org).status_code == 409


def test_reminder_allowed_without_start_time(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org)
    assert _remind(client, event["id"], org).status_code == 200


def test_reminder_message_limit_280(client, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org)
    assert _remind(client, event["id"], org, message="x" * 281).status_code == 422
    assert _remind(client, event["id"], org, message="x" * 280).status_code == 200


def test_reminder_cooldown_24_hours(client, db, setup):
    org, _, _, cid = setup
    event = make_post(client, cid, org)
    assert _remind(client, event["id"], org).status_code == 200
    assert _remind(client, event["id"], org).status_code == 409
    _sql(db, "UPDATE events SET reminder_at = now() - interval '25 hours' WHERE id = :e", e=event["id"])
    assert _remind(client, event["id"], org).status_code == 200


def test_delete_reminder_clears_it(client, setup):
    org, member, _, cid = setup
    event = make_post(client, cid, org)
    _remind(client, event["id"], org)
    assert client.delete(f"/events/{event['id']}/reminder", headers=member).status_code == 403
    assert client.delete(f"/events/{event['id']}/reminder", headers=org).status_code == 204
    assert client.get(f"/events/{event['id']}", headers=org).json()["reminder_at"] is None
    assert event["id"] not in _news_ids(client, member)


def test_news_includes_active_reminder_for_community_member(client, setup):
    org, member, _, cid = setup
    event = make_post(client, cid, org, capacity=5, starts_at=_future())
    assert event["id"] not in _news_ids(client, member)
    _remind(client, event["id"], org)
    assert event["id"] in _news_ids(client, member)


def test_news_excludes_other_communities(client, setup):
    org, _, outsider, cid = setup
    event = make_post(client, cid, org, capacity=5)
    _remind(client, event["id"], org)
    assert event["id"] not in _news_ids(client, outsider)


@pytest.mark.parametrize("ending", ["full", "started", "cancelled", "took_place"])
def test_news_hides_reminder_once_it_is_no_longer_true(client, db, setup, ending):
    org, member, _, cid = setup
    event = make_post(client, cid, org, capacity=1, starts_at=_future())
    _remind(client, event["id"], org)
    assert event["id"] in _news_ids(client, member)
    if ending == "full":
        client.post(f"/events/{event['id']}/join", headers=member)
    elif ending == "started":
        _sql(db, "UPDATE events SET starts_at = now() - interval '1 hour' WHERE id = :e", e=event["id"])
    else:
        client.patch(f"/events/{event['id']}/status", json={"status": ending}, headers=org)
    assert event["id"] not in _news_ids(client, member)


def test_news_orders_recaps_and_reminders_by_time_and_posted_event_is_not_a_reminder(client, db, setup):
    org, member, _, cid = setup
    recap = make_post(client, cid, org)
    client.patch(f"/events/{recap['id']}/status", json={"status": "took_place"}, headers=org)
    client.post(f"/events/{recap['id']}/post", json={}, headers=org)
    reminder = make_post(client, cid, org, capacity=5, starts_at=_future())
    _remind(client, reminder["id"], org)
    # The test runs in one transaction, where now() never moves: set the times explicitly.
    _sql(db, "UPDATE events SET posted_at = now() - interval '1 day' WHERE id = :e", e=recap["id"])
    assert _news_ids(client, member) == [reminder["id"], recap["id"]]
    _sql(db, "UPDATE events SET reminder_at = now() - interval '5 days' WHERE id = :e", e=reminder["id"])
    assert _news_ids(client, member) == [recap["id"], reminder["id"]]
    items = {e["id"]: e for e in client.get("/news", headers=member).json()}
    assert items[recap["id"]]["posted_at"] is not None
    assert items[reminder["id"]]["posted_at"] is None
