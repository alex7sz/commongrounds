"""Posts: events, needs and offers; the newsfeed (posted events), impact and reactions."""
import pytest

from tests.helpers import join, make_community, make_post, make_user


@pytest.fixture
def ada(db):
    return make_user(db, "Ada")


@pytest.fixture
def bob(db):
    return make_user(db, "Bob")


@pytest.fixture
def community(client, ada, bob):
    c = make_community(client, ada[1])
    join(client, c["id"], bob[1])
    return c


def test_create_each_kind_with_its_start_status_place_and_chat(client, ada, community):
    for kind, status in (("event", "planned"), ("need", "open"), ("offer", "open")):
        post = make_post(client, community["id"], ada[1], kind=kind, place="Hof", type="food", capacity=2)
        assert (post["kind"], post["status"], post["place"]) == (kind, status, "Hof")
        assert post["organizer_id"] == str(ada[0].id)
        assert post["participants"] == [
            {"id": str(ada[0].id), "name": "Ada", "role": "organizer", "status": "accepted", "photo_url": None}
        ]
        assert post["chat_id"] is not None


def test_list_my_posts_filters_by_kind_and_only_my_communities(client, db, ada, bob, community):
    make_post(client, community["id"], ada[1], kind="event")
    make_post(client, community["id"], ada[1], kind="need")
    carol, carol_h = make_user(db, "Carol")
    other = make_community(client, carol_h, name="Elsewhere", kind="interest")
    make_post(client, other["id"], carol_h, kind="need")

    needs = client.get("/events?kind=need", headers=bob[1]).json()
    assert [p["kind"] for p in needs] == ["need"]
    assert len(client.get("/events", headers=bob[1]).json()) == 2
    assert len(client.get(f"/communities/{community['id']}/events?kind=event", headers=bob[1]).json()) == 1


def test_list_with_location_adds_distance(client, ada, community):
    make_post(client, community["id"], ada[1], kind="offer", lat=48.2, lon=11.61)
    [post] = client.get("/events?lat=48.196&lon=11.61", headers=ada[1]).json()
    assert 0.3 < post["distance_km"] < 0.6
    assert client.get("/events?lat=48.1", headers=ada[1]).status_code == 422


def test_offer_capacity_makes_it_full(client, db, ada, bob, community):
    offer = make_post(client, community["id"], ada[1], kind="offer", capacity=1)
    assert client.post(f"/events/{offer['id']}/join", headers=bob[1]).status_code == 204
    carol, carol_h = make_user(db, "Carol")
    join(client, community["id"], carol_h)
    resp = client.post(f"/events/{offer['id']}/join", headers=carol_h)
    assert resp.status_code == 409 and resp.json()["detail"] == "This post is full"
    # joining twice is fine and does not count twice
    assert client.post(f"/events/{offer['id']}/join", headers=bob[1]).status_code == 204


def test_status_values_depend_on_kind(client, ada, community):
    event = make_post(client, community["id"], ada[1])
    need = make_post(client, community["id"], ada[1], kind="need")
    assert client.patch(f"/events/{event['id']}/status", json={"status": "done"}, headers=ada[1]).status_code == 422
    assert client.patch(f"/events/{need['id']}/status", json={"status": "took_place"}, headers=ada[1]).status_code == 422
    resp = client.patch(f"/events/{need['id']}/status", json={"status": "done"}, headers=ada[1])
    assert resp.status_code == 200 and resp.json()["status"] == "done"


def test_cannot_join_a_closed_post(client, ada, bob, community):
    need = make_post(client, community["id"], ada[1], kind="need")
    client.patch(f"/events/{need['id']}/status", json={"status": "done"}, headers=ada[1])
    assert client.post(f"/events/{need['id']}/join", headers=bob[1]).status_code == 409


def _finished_event(client, community, headers):
    event = make_post(client, community["id"], headers, type="cleanup")
    resp = client.patch(f"/events/{event['id']}/status", json={"status": "took_place"}, headers=headers)
    assert resp.status_code == 200
    return event


def test_post_to_newsfeed_with_impact(client, ada, bob, community):
    event = _finished_event(client, community, ada[1])
    resp = client.post(
        f"/events/{event['id']}/post",
        json={"caption": "14 bags!", "story": "Long story", "impacts": [{"tag": "litter-bags", "amount": 14}]},
        headers=ada[1],
    )
    assert resp.status_code == 200, resp.text
    posted = resp.json()
    assert posted["posted_at"] is not None and posted["caption"] == "14 bags!"
    assert posted["impacts"] == [{"slug": "litter-bags", "name": "Litter collected", "unit": "bags of litter", "amount": 14.0}]

    feed = client.get("/news", headers=bob[1]).json()
    assert [p["id"] for p in feed] == [event["id"]]
    c = client.get(f"/communities/{community['id']}", headers=bob[1]).json()
    assert c["posted_event_count"] == 1
    assert c["impact"] == [{"slug": "litter-bags", "name": "Litter collected", "unit": "bags of litter", "amount": 14.0}]


def test_post_rules(client, ada, bob, community):
    planned = make_post(client, community["id"], ada[1])
    assert client.post(f"/events/{planned['id']}/post", json={}, headers=ada[1]).status_code == 409
    event = _finished_event(client, community, ada[1])
    assert client.post(f"/events/{event['id']}/post", json={}, headers=bob[1]).status_code == 403
    bad = client.post(f"/events/{event['id']}/post", json={"impacts": [{"tag": "trees", "amount": 1}]}, headers=ada[1])
    assert bad.status_code == 422
    assert client.post(f"/events/{event['id']}/post", json={"caption": "x" * 141}, headers=ada[1]).status_code == 422
    assert client.post(f"/events/{event['id']}/post", json={}, headers=ada[1]).status_code == 200
    assert client.post(f"/events/{event['id']}/post", json={}, headers=ada[1]).status_code == 409
    # a posted event keeps its status
    resp = client.patch(f"/events/{event['id']}/status", json={"status": "planned"}, headers=ada[1])
    assert resp.status_code == 409


def test_unposted_events_are_not_in_the_feed(client, ada, community):
    _finished_event(client, community, ada[1])
    assert client.get("/news", headers=ada[1]).json() == []


def test_reactions(client, db, ada, bob, community):
    event = make_post(client, community["id"], ada[1])
    url = f"/events/{event['id']}/reactions"
    for headers, reaction in ((ada[1], "party"), (bob[1], "party"), (bob[1], "heart")):
        assert client.put(f"{url}/{reaction}", headers=headers).status_code == 204
    assert client.put(f"{url}/party", headers=bob[1]).status_code == 204  # idempotent
    assert client.put(f"{url}/thumbs", headers=bob[1]).status_code == 422

    seen_by_bob = client.get(f"/events/{event['id']}", headers=bob[1]).json()
    assert seen_by_bob["reactions"] == {"party": 2, "heart": 1}
    assert seen_by_bob["my_reactions"] == ["heart", "party"]

    assert client.delete(f"{url}/party", headers=bob[1]).status_code == 204
    assert client.get(f"/events/{event['id']}", headers=bob[1]).json()["my_reactions"] == ["heart"]

    outsider, outsider_h = make_user(db, "Out")
    assert client.put(f"{url}/wow", headers=outsider_h).status_code == 403


def test_impact_tags_endpoint(client):
    tags = client.get("/impact-tags").json()
    assert [(t["slug"], t["unit"]) for t in tags] == [
        ("km-run", "km run"),
        ("donations", "donations"),
        ("litter-bags", "bags of litter"),
    ]
