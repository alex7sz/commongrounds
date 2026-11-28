import json
import time
import uuid

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa

from app.core import auth
from app.core.auth import AppleClaims, AuthError
from app.core.config import settings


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


def test_apple_token_wrong_audience_is_401(client, monkeypatch):
    private_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    jwk = json.loads(jwt.algorithms.RSAAlgorithm.to_jwk(private_key.public_key()))
    jwk.update({"kid": "test-kid", "alg": "RS256", "use": "sig"})
    monkeypatch.setattr(auth, "_fetch_apple_keys", lambda: {"keys": [jwk]})
    auth._keys_cache.clear()
    token = jwt.encode(
        {
            "iss": "https://appleid.apple.com",
            "aud": "com.someone.else",
            "sub": "apple-sub-1",
            "exp": int(time.time()) + 300,
        },
        private_key,
        algorithm="RS256",
        headers={"kid": "test-kid"},
    )
    with pytest.raises(AuthError):
        auth.verify_apple_token(token)
    resp = client.post("/auth/apple", json={"identity_token": token})
    assert resp.status_code == 401
