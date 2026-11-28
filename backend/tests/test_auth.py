import json
import time
import uuid

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa

from app.core import auth
from app.core.auth import AppleClaims, AuthError
from app.core.config import settings


@pytest.fixture(autouse=True)
def _clear_apple_keys_cache():
    auth._keys_cache.clear()
    yield
    auth._keys_cache.clear()


def _fake_apple(monkeypatch, sub="apple-sub-1", email="a@example.com"):
    monkeypatch.setattr(auth, "verify_apple_token", lambda token: AppleClaims(sub=sub, email=email))


def _login(client, name="Ada"):
    return client.post("/auth/apple", json={"identity_token": "x", "name": name})


def test_first_login_creates_user_and_returns_token(client, monkeypatch):
    _fake_apple(monkeypatch)
    resp = _login(client)
    assert resp.status_code == 200
    body = resp.json()
    user_id = uuid.UUID(body["user_id"])
    claims = jwt.decode(body["access_token"], settings.jwt_secret, algorithms=["HS256"])
    assert claims["sub"] == str(user_id)
    assert claims["exp"] - time.time() > 6 * 24 * 3600


def test_second_login_same_sub_returns_same_user_id(client, monkeypatch):
    _fake_apple(monkeypatch)
    first = _login(client).json()
    second = _login(client, name=None).json()
    assert first["user_id"] == second["user_id"]


def test_me_with_token_returns_user(client, monkeypatch):
    _fake_apple(monkeypatch)
    body = _login(client).json()
    resp = client.get("/me", headers={"Authorization": f"Bearer {body['access_token']}"})
    assert resp.status_code == 200
    assert resp.json()["id"] == body["user_id"]
    assert resp.json()["name"] == "Ada"


def test_me_without_token_is_401(client):
    assert client.get("/me").status_code == 401


def test_me_with_tampered_token_is_401(client, monkeypatch):
    _fake_apple(monkeypatch)
    token = _login(client).json()["access_token"]
    head, payload, sig = token.split(".")
    tampered = f"{head}.{payload}.{'A' * len(sig)}"
    resp = client.get("/me", headers={"Authorization": f"Bearer {tampered}"})
    assert resp.status_code == 401


def test_me_with_expired_token_is_401(client, monkeypatch):
    _fake_apple(monkeypatch)
    user_id = _login(client).json()["user_id"]
    expired = jwt.encode(
        {"sub": user_id, "exp": int(time.time()) - 10}, settings.jwt_secret, algorithm="HS256"
    )
    resp = client.get("/me", headers={"Authorization": f"Bearer {expired}"})
    assert resp.status_code == 401


def _apple_setup(monkeypatch):
    private_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    jwk = json.loads(jwt.algorithms.RSAAlgorithm.to_jwk(private_key.public_key()))
    jwk.update({"kid": "test-kid", "alg": "RS256", "use": "sig"})
    monkeypatch.setattr(auth, "_fetch_apple_keys", lambda: {"keys": [jwk]})
    auth._keys_cache.clear()
    return private_key


def _apple_token(private_key, aud=None, exp_offset=300):
    return jwt.encode(
        {
            "iss": "https://appleid.apple.com",
            "aud": aud or settings.apple_bundle_id,
            "sub": "apple-sub-1",
            "exp": int(time.time()) + exp_offset,
        },
        private_key,
        algorithm="RS256",
        headers={"kid": "test-kid"},
    )


def test_apple_token_valid_returns_claims(monkeypatch):
    token = _apple_token(_apple_setup(monkeypatch))
    claims = auth.verify_apple_token(token)
    assert isinstance(claims, AppleClaims)
    assert claims.sub == "apple-sub-1"


def test_apple_token_wrong_audience_is_401(client, monkeypatch):
    token = _apple_token(_apple_setup(monkeypatch), aud="com.someone.else")
    with pytest.raises(AuthError):
        auth.verify_apple_token(token)
    resp = client.post("/auth/apple", json={"identity_token": token})
    assert resp.status_code == 401


def test_apple_token_expired_is_401(client, monkeypatch):
    token = _apple_token(_apple_setup(monkeypatch), exp_offset=-3600)
    with pytest.raises(AuthError):
        auth.verify_apple_token(token)
    resp = client.post("/auth/apple", json={"identity_token": token})
    assert resp.status_code == 401


def test_dev_login_only_when_enabled_and_one_user_per_name(client, monkeypatch):
    import dataclasses

    from app.modules.users import router as users_router

    monkeypatch.setattr(users_router, "settings", dataclasses.replace(users_router.settings, dev_login=False))
    assert client.post("/auth/dev", json={"name": "Ada"}).status_code == 404

    monkeypatch.setattr(users_router, "settings", dataclasses.replace(users_router.settings, dev_login=True))
    first = client.post("/auth/dev", json={"name": "Ada"}).json()
    second = client.post("/auth/dev", json={"name": " ada "}).json()
    assert first["user_id"] == second["user_id"]
    me = client.get("/me", headers={"Authorization": f"Bearer {first['access_token']}"}).json()
    assert me["name"] == "Ada"


def test_login_fills_in_a_missing_name_but_keeps_an_existing_one(client, monkeypatch):
    _fake_apple(monkeypatch, sub="apple-sub-name")

    def login(name):
        token = client.post("/auth/apple", json={"identity_token": "t", "name": name}).json()["access_token"]
        return client.get("/me", headers={"Authorization": f"Bearer {token}"}).json()["name"]

    assert login(None) is None
    assert login("Marcel Dietl") == "Marcel Dietl"
    assert login("Someone Else") == "Marcel Dietl"
    assert login(None) == "Marcel Dietl"
