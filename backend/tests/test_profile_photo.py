"""Profile photos: set, replace, delete, and where they show up (me, participants, members, chats)."""
import pytest

from app.core.storage import LocalStorage
from app.modules.users import router as users_router
from tests.helpers import join, make_community, make_post, make_user

JPEG = b"\xff\xd8\xff\xe0" + b"\x00" * 64


@pytest.fixture(autouse=True)
def storage(tmp_path, monkeypatch):
    local = LocalStorage(str(tmp_path))
    monkeypatch.setattr(users_router, "get_storage", lambda: local)
    return tmp_path


def put(client, headers, data=JPEG, name="me.jpg"):
    return client.put("/me/photo", files={"file": (name, data, "image/jpeg")}, headers=headers)


def test_no_photo_by_default(client, db):
    ada = make_user(db, "Ada")
    assert client.get("/me", headers=ada[1]).json()["photo_url"] is None


def test_set_replace_and_delete_my_photo(client, db, storage):
    ada = make_user(db, "Ada")
    first = put(client, ada[1])
    assert first.status_code == 200
    url = first.json()["photo_url"]
    assert f"/users/{ada[0].id}/" in url and url.endswith(".jpg")
    assert client.get("/me", headers=ada[1]).json()["photo_url"] == url
    assert len(list((storage / "users" / str(ada[0].id)).iterdir())) == 1

    second = put(client, ada[1]).json()["photo_url"]
    assert second != url
    assert len(list((storage / "users" / str(ada[0].id)).iterdir())) == 1  # the old file is gone

    assert client.delete("/me/photo", headers=ada[1]).status_code == 204
    assert client.get("/me", headers=ada[1]).json()["photo_url"] is None
    assert list((storage / "users" / str(ada[0].id)).iterdir()) == []


def test_only_images_and_at_most_5_mb(client, db):
    ada = make_user(db, "Ada")
    assert put(client, ada[1], data=b"not an image at all").status_code == 415
    assert put(client, ada[1], data=JPEG + b"\x00" * (5 * 1024 * 1024)).status_code == 413
    assert client.put("/me/photo", files={"file": ("x.jpg", JPEG, "image/jpeg")}).status_code in (401, 403)


def test_photo_shows_for_participants_members_and_chats(client, db):
    ada, bob = make_user(db, "Ada"), make_user(db, "Bob")
    community = make_community(client, ada[1])
    join(client, community["id"], bob[1])
    url = put(client, ada[1]).json()["photo_url"]
    event = make_post(client, community["id"], ada[1])

    shown = client.get(f"/events/{event['id']}", headers=bob[1]).json()["participants"]
    assert {p["name"]: p["photo_url"] for p in shown} == {"Ada": url}

    members = client.get(f"/communities/{community['id']}/members", headers=bob[1]).json()
    assert {m["name"]: m["photo_url"] for m in members} == {"Ada": url, "Bob": None}

    sent = client.post(f"/chats/{event['chat_id']}/messages", json={"text": "Hi"}, headers=ada[1])
    assert sent.json()["user_photo_url"] == url
    messages = client.get(f"/chats/{event['chat_id']}/messages", headers=ada[1]).json()
    assert messages[0]["user_photo_url"] == url
    chat = client.get(f"/chats/{event['chat_id']}", headers=ada[1]).json()
    assert chat["last_message"]["user_photo_url"] == url
    assert {m["name"]: m["photo_url"] for m in chat["members"]} == {"Ada": url}
