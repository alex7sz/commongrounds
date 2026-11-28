"""Event, community and direct chats: who is in them, messages, polling and unread counts."""
import pytest
from sqlalchemy import text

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


def _chats(client, headers):
    return {c["id"]: c for c in client.get("/chats", headers=headers).json()}


def test_community_chat_is_for_members(client, db, ada, bob, community):
    chat_id = community["chat_id"]
    assert chat_id in _chats(client, bob[1])
    chat = _chats(client, bob[1])[chat_id]
    assert chat["kind"] == "community" and chat["title"] == community["name"]
    assert {m["name"] for m in chat["members"]} == {"Ada", "Bob"}

    outsider, outsider_h = make_user(db, "Out")
    assert client.get(f"/chats/{chat_id}/messages", headers=outsider_h).status_code == 403
    assert client.post(f"/communities/{community['id']}/leave", headers=bob[1]).status_code == 204
    assert chat_id not in _chats(client, bob[1])


def test_event_chat_is_for_accepted_participants(client, ada, bob, community):
    event = make_post(client, community["id"], ada[1], name="Picnic", kind="need", type="care")
    chat_id = event["chat_id"]
    assert chat_id not in _chats(client, bob[1])
    assert client.post(f"/events/{event['id']}/join", headers=bob[1]).status_code == 204
    chat = _chats(client, bob[1])[chat_id]
    assert (chat["kind"], chat["title"], chat["event_kind"], chat["event_type"]) == ("event", "Picnic", "need", "care")
    assert chat["community_id"] == community["id"]


def test_messages_polling_and_unread(client, ada, bob, community):
    chat_id = community["chat_id"]
    first = client.post(f"/chats/{chat_id}/messages", json={"text": "Hello"}, headers=ada[1])
    assert first.status_code == 201
    assert first.json()["user_name"] == "Ada"
    client.post(f"/chats/{chat_id}/messages", json={"text": "Second"}, headers=ada[1])

    assert _chats(client, bob[1])[chat_id]["unread"] == 2
    assert _chats(client, ada[1])[chat_id]["unread"] == 0
    assert _chats(client, bob[1])[chat_id]["last_message"]["text"] == "Second"

    messages = client.get(f"/chats/{chat_id}/messages", headers=bob[1]).json()
    assert [m["text"] for m in messages] == ["Hello", "Second"]
    assert client.get(
        f"/chats/{chat_id}/messages", params={"since": messages[-1]["created_at"]}, headers=bob[1]
    ).json() == []

    assert client.post(f"/chats/{chat_id}/read", headers=bob[1]).status_code == 204
    assert _chats(client, bob[1])[chat_id]["unread"] == 0
    assert client.post(f"/chats/{chat_id}/messages", json={"text": ""}, headers=bob[1]).status_code == 422


def test_since_returns_only_newer_messages(client, db, ada, community):
    chat_id = community["chat_id"]
    db.execute(
        text("INSERT INTO messages (chat_id, user_id, text, created_at) VALUES (:c, :u, 'old', now() - interval '1 hour')"),
        {"c": chat_id, "u": ada[0].id},
    )
    client.post(f"/chats/{chat_id}/messages", json={"text": "new"}, headers=ada[1])
    messages = client.get(f"/chats/{chat_id}/messages", headers=ada[1]).json()
    newer = client.get(f"/chats/{chat_id}/messages", params={"since": messages[0]["created_at"]}, headers=ada[1])
    assert [m["text"] for m in newer.json()] == ["new"]


def test_direct_chat_with_the_organizer(client, db, ada, bob):
    resp = client.post("/chats/direct", json={"user_id": str(ada[0].id)}, headers=bob[1])
    assert resp.status_code == 200, resp.text
    chat = resp.json()
    assert (chat["kind"], chat["title"], chat["community_id"]) == ("direct", "Ada", None)
    # the same pair always gets the same chat, from either side
    again = client.post("/chats/direct", json={"user_id": str(bob[0].id)}, headers=ada[1]).json()
    assert again["id"] == chat["id"] and again["title"] == "Bob"

    carol, carol_h = make_user(db, "Carol")
    assert client.get(f"/chats/{chat['id']}", headers=carol_h).status_code == 403
    assert client.post("/chats/direct", json={"user_id": str(bob[0].id)}, headers=bob[1]).status_code == 422
    missing = client.post("/chats/direct", json={"user_id": "00000000-0000-4000-8000-000000000000"}, headers=bob[1])
    assert missing.status_code == 404


def test_chats_need_auth(client):
    assert client.get("/chats").status_code == 401
