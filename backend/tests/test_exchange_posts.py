"""Requests (needs) and offers can be posted to the newsfeed once they are done, and open requests can call
for more helpers, like events do."""
import pytest

from tests.helpers import join, make_community, make_post, make_user


@pytest.fixture
def setup(client, db):
    owner = make_user(db, "Charity")
    member = make_user(db, "Bob")
    outsider = make_user(db, "Out")
    community = make_community(client, owner[1])
    join(client, community["id"], member[1])
    return owner[1], member[1], outsider[1], community["id"]


def _status(client, post_id, headers, status):
    return client.patch(f"/events/{post_id}/status", json={"status": status}, headers=headers)


def _news_ids(client, headers):
    return [e["id"] for e in client.get("/news", headers=headers).json()]


def test_a_done_request_can_be_posted_and_shows_in_the_news(client, setup):
    owner, member, _, cid = setup
    need = make_post(client, cid, owner, kind="need", name="Winter coats", capacity=3)
    assert _status(client, need["id"], owner, "done").status_code == 200
    resp = client.post(
        f"/events/{need['id']}/post",
        json={"caption": "We got everything!", "story": "Thank you all", "impacts": []},
        headers=owner,
    )
    assert resp.status_code == 200, resp.text
    assert resp.json()["posted_at"] is not None
    assert need["id"] in _news_ids(client, member)


def test_a_done_offer_can_be_posted(client, setup):
    owner, _, _, cid = setup
    offer = make_post(client, cid, owner, kind="offer", name="Kids bike", capacity=1)
    _status(client, offer["id"], owner, "done")
    assert client.post(f"/events/{offer['id']}/post", json={"caption": "Found a home"}, headers=owner).status_code == 200


@pytest.mark.parametrize("kind", ["need", "offer"])
def test_open_or_cancelled_posts_cannot_be_posted(client, setup, kind):
    owner, _, _, cid = setup
    item = make_post(client, cid, owner, kind=kind, name="Thing")
    assert client.post(f"/events/{item['id']}/post", json={}, headers=owner).status_code == 409
    _status(client, item["id"], owner, "cancelled")
    assert client.post(f"/events/{item['id']}/post", json={}, headers=owner).status_code == 409


def test_only_the_owner_posts_and_a_post_cannot_be_posted_twice(client, setup):
    owner, member, _, cid = setup
    need = make_post(client, cid, owner, kind="need", name="Food")
    _status(client, need["id"], owner, "done")
    assert client.post(f"/events/{need['id']}/post", json={}, headers=member).status_code == 403
    assert client.post(f"/events/{need['id']}/post", json={}, headers=owner).status_code == 200
    assert client.post(f"/events/{need['id']}/post", json={}, headers=owner).status_code == 409


def test_the_post_of_a_request_can_be_edited(client, setup):
    owner, _, _, cid = setup
    need = make_post(client, cid, owner, kind="need", name="Food")
    _status(client, need["id"], owner, "done")
    client.post(f"/events/{need['id']}/post", json={"caption": "first"}, headers=owner)
    resp = client.patch(f"/events/{need['id']}/post", json={"caption": "second", "impacts": []}, headers=owner)
    assert resp.status_code == 200 and resp.json()["caption"] == "second"


def test_an_open_request_can_call_for_more_helpers(client, setup):
    owner, member, outsider, cid = setup
    need = make_post(client, cid, owner, kind="need", name="Food", capacity=4)
    resp = client.post(f"/events/{need['id']}/reminder", json={"message": "Still 4 donors missing"}, headers=owner)
    assert resp.status_code == 200, resp.text
    assert resp.json()["spots_left"] == 4
    assert need["id"] in _news_ids(client, member)
    assert need["id"] not in _news_ids(client, outsider)


def test_the_request_reminder_disappears_when_it_is_done_cancelled_or_covered(client, setup):
    owner, member, _, cid = setup
    covered = make_post(client, cid, owner, kind="need", name="A", capacity=1)
    done = make_post(client, cid, owner, kind="need", name="B", capacity=3)
    cancelled = make_post(client, cid, owner, kind="need", name="C", capacity=3)
    for need in (covered, done, cancelled):
        assert client.post(f"/events/{need['id']}/reminder", json={}, headers=owner).status_code == 200
    client.post(f"/events/{covered['id']}/join", headers=member)  # the one donor needed has come
    _status(client, done["id"], owner, "done")
    _status(client, cancelled["id"], owner, "cancelled")
    news = _news_ids(client, member)
    assert covered["id"] not in news and done["id"] not in news and cancelled["id"] not in news


def test_reminder_rules_for_requests_and_offers(client, setup):
    owner, member, _, cid = setup
    need = make_post(client, cid, owner, kind="need", name="Food", capacity=2)
    assert client.post(f"/events/{need['id']}/reminder", json={}, headers=member).status_code == 403
    assert client.post(f"/events/{need['id']}/reminder", json={}, headers=owner).status_code == 200
    assert client.post(f"/events/{need['id']}/reminder", json={}, headers=owner).status_code == 409  # once a day
    offer = make_post(client, cid, owner, kind="offer", name="Bike", capacity=1)
    assert client.post(f"/events/{offer['id']}/reminder", json={}, headers=owner).status_code == 409
    done = make_post(client, cid, owner, kind="need", name="Done one")
    _status(client, done["id"], owner, "done")
    assert client.post(f"/events/{done['id']}/reminder", json={}, headers=owner).status_code == 409
