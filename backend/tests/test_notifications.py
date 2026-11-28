"""Device tokens and APNs chat pushes (APNs itself is faked)."""
import dataclasses

import httpx
import jwt
import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec

from app.modules.notifications import apns
from tests.helpers import join, make_community, make_user

TOKEN = "ab" * 32


@pytest.fixture
def p8():
    key = ec.generate_private_key(ec.SECP256R1())
    return key.private_bytes(
        serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()
    ).decode()


@pytest.fixture
def apns_on(monkeypatch, p8):
    monkeypatch.setattr(apns, "settings", dataclasses.replace(
        apns.settings, apns_key=p8, apns_key_id="KEY1234567", apns_team_id="TEAM123456", apns_sandbox=True))
    monkeypatch.setattr(apns, "_cached", None)


def _count(db, user_id):
    from sqlalchemy import text
    return db.execute(text("SELECT count(*) FROM device_tokens WHERE user_id = :u"), {"u": user_id}).scalar()


def test_register_is_idempotent_and_unregister_removes(client, db):
    ada, h = make_user(db, "Ada")
    body = {"token": TOKEN}
    assert client.post("/notifications/device-token", json=body, headers=h).status_code == 204
    assert client.post("/notifications/device-token", json=body, headers=h).status_code == 204
    assert _count(db, ada.id) == 1
    assert client.request("DELETE", "/notifications/device-token", json=body, headers=h).status_code == 204
    assert _count(db, ada.id) == 0


def test_token_moves_to_the_user_who_logged_in_last(client, db):
    (ada, ha), (bob, hb) = make_user(db, "Ada"), make_user(db, "Bob")
    client.post("/notifications/device-token", json={"token": TOKEN}, headers=ha)
    client.post("/notifications/device-token", json={"token": TOKEN}, headers=hb)
    assert (_count(db, ada.id), _count(db, bob.id)) == (0, 1)


def test_device_token_requires_login(client):
    assert client.post("/notifications/device-token", json={"token": TOKEN}).status_code in (401, 403)


def test_message_pushes_to_other_members_only(client, db, apns_on, monkeypatch):
    (ada, ha), (bob, hb) = make_user(db, "Ada"), make_user(db, "Bob")
    community = make_community(client, ha)
    chat_id = community["chat_id"]
    join(client, community["id"], hb)
    client.post("/notifications/device-token", json={"token": TOKEN}, headers=hb)
    client.post("/notifications/device-token", json={"token": "cd" * 32}, headers=ha)

    sent = []
    monkeypatch.setattr(apns, "send_chat_message", lambda *a: sent.append(a))
    resp = client.post(f"/chats/{chat_id}/messages", json={"text": "Hello"}, headers=ha)
    assert resp.status_code == 201
    tokens, title, body, sent_chat = sent[0]
    assert tokens == [TOKEN] and body == "Ada: Hello" and str(sent_chat) == chat_id


def test_no_push_when_apns_not_configured(client, db, monkeypatch):
    (ada, ha), (bob, hb) = make_user(db, "Ada"), make_user(db, "Bob")
    community = make_community(client, ha)
    join(client, community["id"], hb)
    client.post("/notifications/device-token", json={"token": TOKEN}, headers=hb)
    sent = []
    monkeypatch.setattr(apns, "send_chat_message", lambda *a: sent.append(a))
    assert client.post(f"/chats/{community['chat_id']}/messages", json={"text": "Hi"}, headers=ha).status_code == 201
    assert sent == []


def test_send_builds_signed_request_and_prunes_dead_tokens(apns_on, monkeypatch, p8):
    seen, forgotten = [], []

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append(request)
        if request.url.path.endswith("dead"):
            return httpx.Response(410, json={"reason": "Unregistered"})
        return httpx.Response(200)

    real = httpx.Client
    monkeypatch.setattr(apns.httpx, "Client", lambda **kw: real(transport=httpx.MockTransport(handler)))
    monkeypatch.setattr(apns, "_forget", forgotten.extend)

    import uuid
    apns.send_chat_message(["good", "dead"], "Freimann", "Ada: Hi", uuid.uuid4())
    good = seen[0]
    assert good.url.host == "api.sandbox.push.apple.com"
    assert good.headers["apns-topic"] == "com.szuminska.commonground"
    header = jwt.get_unverified_header(good.headers["authorization"].removeprefix("bearer "))
    assert header["alg"] == "ES256" and header["kid"] == "KEY1234567"
    assert forgotten == ["dead"]
