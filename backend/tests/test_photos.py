"""Photo uploads for posts: who may upload, file checks, order, delete, and photos in post responses."""
import pytest

from app.core.storage import LocalStorage
from app.modules.photos import router as photos_router
from tests.helpers import join, make_community, make_post, make_user

JPEG = b"\xff\xd8\xff\xe0" + b"\x00" * 64
PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


@pytest.fixture(autouse=True)
def storage(tmp_path, monkeypatch):
    local = LocalStorage(str(tmp_path))
    monkeypatch.setattr(photos_router, "get_storage", lambda: local)
    return tmp_path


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


def upload(client, post_id, headers, data=JPEG, name="p.jpg", **form):
    return client.post(f"/events/{post_id}/photos", files={"file": (name, data, "image/jpeg")},
                       data=form, headers=headers)


def test_participant_can_upload_after_event_took_place_and_after_posting(client, ada, bob, community):
    event = make_post(client, community["id"], ada[1])
    client.post(f"/events/{event['id']}/join", headers=bob[1])
    client.patch(f"/events/{event['id']}/status", json={"status": "took_place"}, headers=ada[1])
    assert upload(client, event["id"], bob[1]).status_code == 201
    assert upload(client, event["id"], ada[1]).status_code == 201
    assert client.post(f"/events/{event['id']}/post", json={}, headers=ada[1]).status_code == 200
    assert upload(client, event["id"], bob[1]).status_code == 201
    assert upload(client, event["id"], ada[1]).status_code == 201


def test_non_participant_cannot_upload_after_posting(client, ada, bob, community):
    event = make_post(client, community["id"], ada[1])
    client.patch(f"/events/{event['id']}/status", json={"status": "took_place"}, headers=ada[1])
    client.post(f"/events/{event['id']}/post", json={}, headers=ada[1])
    assert upload(client, event["id"], bob[1]).status_code == 403


def test_organizer_reorders_photos_and_the_first_becomes_the_cover(client, ada, bob, community):
    event = make_post(client, community["id"], ada[1])
    client.post(f"/events/{event['id']}/join", headers=bob[1])
    ids = [upload(client, event["id"], h).json()["id"] for h in (ada[1], bob[1], ada[1])]
    resp = client.put(f"/events/{event['id']}/photos/order", json={"ids": [ids[2], ids[0], ids[1]]}, headers=ada[1])
    assert resp.status_code == 204, resp.text
    photos = client.get(f"/events/{event['id']}", headers=ada[1]).json()["photos"]
    assert [p["id"] for p in photos] == [ids[2], ids[0], ids[1]]
    assert [p["position"] for p in photos] == [0, 1, 2]


def test_reorder_needs_organizer_and_exactly_the_events_photos(client, ada, bob, community):
    event = make_post(client, community["id"], ada[1])
    client.post(f"/events/{event['id']}/join", headers=bob[1])
    first = upload(client, event["id"], ada[1]).json()["id"]
    second = upload(client, event["id"], ada[1]).json()["id"]
    url = f"/events/{event['id']}/photos/order"
    assert client.put(url, json={"ids": [second, first]}, headers=bob[1]).status_code == 403
    assert client.put(url, json={"ids": [first]}, headers=ada[1]).status_code == 422  # one missing
    assert client.put(url, json={"ids": [first, first]}, headers=ada[1]).status_code == 422  # duplicate
    stranger = "00000000-0000-4000-8000-000000000000"
    assert client.put(url, json={"ids": [first, stranger]}, headers=ada[1]).status_code == 422
    missing = "00000000-0000-4000-8000-000000000001"
    assert client.put(f"/events/{missing}/photos/order", json={"ids": []}, headers=ada[1]).status_code == 404
    photos = client.get(f"/events/{event['id']}", headers=ada[1]).json()["photos"]
    assert [p["id"] for p in photos] == [first, second]  # untouched


def test_participants_upload_event_photos_in_order(client, ada, bob, community, storage):
    event = make_post(client, community["id"], ada[1])
    assert upload(client, event["id"], bob[1]).status_code == 403  # has not joined
    client.post(f"/events/{event['id']}/join", headers=bob[1])

    first = upload(client, event["id"], ada[1], width=1600, height=1200)
    assert first.status_code == 201, first.text
    second = upload(client, event["id"], bob[1], data=PNG, name="p.png")
    assert second.status_code == 201

    photos = client.get(f"/events/{event['id']}", headers=bob[1]).json()["photos"]
    assert [p["id"] for p in photos] == [first.json()["id"], second.json()["id"]]
    assert [p["position"] for p in photos] == [0, 1]
    assert (photos[0]["width"], photos[0]["height"]) == (1600, 1200)
    assert photos[0]["url"].endswith(f"/events/{event['id']}/{photos[0]['id']}.jpg")
    assert photos[1]["url"].endswith(".png")
    assert (storage / "events" / event["id"] / f"{photos[0]['id']}.jpg").read_bytes() == JPEG


def test_only_the_owner_adds_photos_to_an_offer(client, ada, bob, community):
    offer = make_post(client, community["id"], ada[1], kind="offer", capacity=1)
    client.post(f"/events/{offer['id']}/join", headers=bob[1])
    assert upload(client, offer["id"], bob[1]).status_code == 403
    for _ in range(3):  # several photos for the offer's carousel
        assert upload(client, offer["id"], ada[1]).status_code == 201
    [mine] = client.get("/events?kind=offer", headers=bob[1]).json()
    assert len(mine["photos"]) == 3


def test_rejects_non_images_and_big_files(client, ada, community, monkeypatch):
    event = make_post(client, community["id"], ada[1])
    resp = upload(client, event["id"], ada[1], data=b"%PDF-1.7 not an image", name="x.jpg")
    assert resp.status_code == 415
    monkeypatch.setattr(photos_router, "MAX_BYTES", 10)
    assert upload(client, event["id"], ada[1]).status_code == 413
    assert upload(client, "00000000-0000-4000-8000-000000000000", ada[1]).status_code == 404


def test_photo_limit_per_post(client, ada, community, monkeypatch):
    monkeypatch.setattr(photos_router, "MAX_PHOTOS_PER_POST", 2)
    event = make_post(client, community["id"], ada[1])
    assert [upload(client, event["id"], ada[1]).status_code for _ in range(3)] == [201, 201, 409]


def test_delete_by_uploader_or_organizer(client, db, ada, bob, community, storage):
    event = make_post(client, community["id"], ada[1])
    client.post(f"/events/{event['id']}/join", headers=bob[1])
    bobs = upload(client, event["id"], bob[1]).json()
    adas = upload(client, event["id"], ada[1]).json()

    assert client.delete(f"/photos/{adas['id']}", headers=bob[1]).status_code == 403
    assert client.delete(f"/photos/{bobs['id']}", headers=ada[1]).status_code == 204  # organizer
    assert client.delete(f"/photos/{adas['id']}", headers=ada[1]).status_code == 204  # uploader
    assert client.delete(f"/photos/{adas['id']}", headers=ada[1]).status_code == 404
    assert client.get(f"/events/{event['id']}", headers=ada[1]).json()["photos"] == []
    assert not list((storage / "events" / event["id"]).iterdir())


def test_upload_needs_auth(client, ada, community):
    event = make_post(client, community["id"], ada[1])
    assert upload(client, event["id"], {}).status_code == 401
