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


def test_email_registration_and_login_hashes_password(client, monkeypatch):
    import dataclasses

    from app.modules.users import router as users_router

    monkeypatch.setattr(users_router, "settings", dataclasses.replace(users_router.settings, dev_login=True))
    registered = client.post(
        "/auth/email/register", json={"name": "Email Ada", "email": "ADA@example.com", "password": "correct horse"}
    )
    assert registered.status_code == 200
    token = registered.json()["access_token"]
    me = client.get("/me", headers={"Authorization": f"Bearer {token}"}).json()
    assert me["email"] == "ada@example.com" and me["account_type"] == "member"

    wrong = client.post("/auth/email/login", json={"email": "ada@example.com", "password": "wrongpass"})
    assert wrong.status_code == 401
    right = client.post("/auth/email/login", json={"email": "ada@example.com", "password": "correct horse"})
    assert right.status_code == 200


def test_email_registration_needs_no_email_confirmation(client, monkeypatch):
    import dataclasses

    from app.modules.users import router as users_router

    monkeypatch.setattr(
        users_router, "settings", dataclasses.replace(users_router.settings, dev_login=False, smtp_host=None)
    )
    registered = client.post(
        "/auth/email/register", json={"name": "Cloud Ada", "email": "cloud@example.com", "password": "correct horse"}
    )
    assert registered.status_code == 200
    login = client.post("/auth/email/login", json={"email": "cloud@example.com", "password": "correct horse"})
    assert login.status_code == 200


def test_charity_registration_is_pending_without_demo_code(client, monkeypatch):
    import dataclasses

    from app.modules.users import router as users_router

    monkeypatch.setattr(
        users_router, "settings", dataclasses.replace(users_router.settings, dev_login=False, charity_demo_code=None)
    )
    monkeypatch.setattr(users_router, "_send_auth_email", lambda *args: None)
    response = client.post(
        "/auth/charity/register",
        json={
            "name": "Org Admin", "email": "hello@charity.example", "password": "correct horse",
            "legal_name": "Example Charity", "website_url": "https://charity.example",
            "donation_url": "https://charity.example/donate", "city": "Munich",
        },
    )
    assert response.status_code == 200
    headers = {"Authorization": f"Bearer {response.json()['access_token']}"}
    charity = client.get("/me/charity", headers=headers)
    assert charity.status_code == 200 and charity.json()["verification_status"] == "pending"


def test_charity_demo_code_verifies_only_in_dev(client, monkeypatch):
    import dataclasses

    from app.modules.users import router as users_router

    monkeypatch.setattr(
        users_router, "settings", dataclasses.replace(users_router.settings, dev_login=True, charity_demo_code="demo")
    )
    response = client.post(
        "/auth/charity/register",
        json={
            "name": "Org Admin", "email": "demo@charity.example", "password": "correct horse",
            "legal_name": "Demo Charity", "website_url": "https://demo.example",
            "donation_url": "https://demo.example/donate", "city": "Munich", "demo_code": "demo",
        },
    )
    assert response.status_code == 200
    headers = {"Authorization": f"Bearer {response.json()['access_token']}"}
    assert client.get("/me/charity", headers=headers).json()["verification_status"] == "verified"


def _setup(monkeypatch, proof=None):
    import dataclasses

    from app.modules.users import charity_trust, router as users_router

    monkeypatch.setattr(
        users_router, "settings", dataclasses.replace(users_router.settings, dev_login=False, charity_demo_code=None,
                             smtp_host="smtp.test", require_email_verification=False)
    )
    tokens = []
    monkeypatch.setattr(users_router, "_send_auth_email", lambda r, s, b, raw: tokens.append(raw))
    monkeypatch.setattr(charity_trust, "fetch_proof", lambda host: proof(host) if proof else "")
    return tokens


def _register(client, email, website, legal="Org e.V.", donation=None):
    return client.post("/auth/charity/register", json={
        "name": "Org", "email": email, "password": "correct horse", "legal_name": legal,
        "website_url": website, "donation_url": donation or website + "/donate", "city": "Munich",
    })


def _auth(response):
    return {"Authorization": f"Bearer {response.json()['access_token']}"}


def test_badge_needs_email_on_domain_and_website_proof(client, monkeypatch):
    _setup(monkeypatch)
    r = _register(client, "info@dm-help.example", "https://www.dm-help.example")
    assert r.status_code == 200
    h = _auth(r)
    me = client.get("/me/charity", headers=h).json()
    assert me["verification_status"] == "pending"
    # wrong proof is rejected
    assert client.post("/me/charity/check-website", headers=h).status_code == 422
    # right proof + email on the charity's domain = verified
    from app.modules.users import charity_trust
    monkeypatch.setattr(charity_trust, "fetch_proof", lambda host: f"hello {me['proof_token']}")
    out = client.post("/me/charity/check-website", headers=h).json()
    assert out["verification_status"] == "verified" and out["website_proven"] and out["email_confirmed"]


def test_free_mail_never_verifies_even_with_proof(client, monkeypatch):
    _setup(monkeypatch, proof=lambda host: "x" * 40)
    r = _register(client, "someone@gmail.com", "https://gmail.com", legal="Mail Org")
    h = _auth(r)
    token = client.get("/me/charity", headers=h).json()["proof_token"]
    from app.modules.users import charity_trust
    monkeypatch.setattr(charity_trust, "fetch_proof", lambda host: token)
    assert client.post("/me/charity/check-website", headers=h).json()["verification_status"] == "pending"


def test_donation_link_must_be_on_own_site_or_known_platform(client, monkeypatch):
    _setup(monkeypatch)
    bad = _register(client, "a@good-cause.example", "https://good-cause.example", donation="https://evil.example/pay")
    assert bad.status_code == 422
    ok = _register(client, "a@good-cause.example", "https://good-cause.example", donation="https://www.paypal.me/goodcause")
    assert ok.status_code == 200


def test_duplicates_and_lookalikes_are_rejected(client, monkeypatch):
    _setup(monkeypatch)
    assert _register(client, "a@rotes-kreuz.example", "https://rotes-kreuz.example", legal="Rotes Kreuz Muenchen").status_code == 200
    assert _register(client, "b@x.example", "https://rotes-kreuz.example", legal="Other").status_code == 409
    assert _register(client, "c@x.example", "https://rotes-kreuz-muenchen.example", legal="rotes kreuz münchen").status_code == 409
    assert _register(client, "d@x.example", "https://rotes-kreuzz.example", legal="Different Name").status_code == 409


def test_reports_suspend_the_badge(client, monkeypatch):
    _setup(monkeypatch)
    r = _register(client, "a@clean-water.example", "https://clean-water.example", legal="Clean Water")
    cid = client.get("/me/charity", headers=_auth(r)).json()["id"]
    statuses = []
    for n in range(3):
        u = client.post("/auth/email/register", json={"name": f"U{n}", "email": f"u{n}@example.com", "password": "correct horse"})
        assert u.status_code == 200
        client.post("/auth/email/login", json={"email": f"u{n}@example.com", "password": "correct horse"})
        rep = client.post(f"/charities/{cid}/report", json={"reason": "fake donation page"}, headers=_auth(u))
        assert rep.status_code == 200
    assert client.get("/me/charity", headers=_auth(r)).json()["verification_status"] == "suspended"
    # reporting twice or reporting yourself does not count
    assert client.post(f"/charities/{cid}/report", json={"reason": "my own"}, headers=_auth(r)).status_code == 422


def test_demo_verify_toggle_only_works_in_dev(client, monkeypatch):
    import dataclasses

    from app.modules.users import router as users_router

    body = lambda n: {"name": "O", "email": f"o@{n}.example", "password": "correct horse", "legal_name": f"Toggle {n}",
                      "website_url": f"https://{n}.example", "donation_url": f"https://{n}.example/d", "city": "Munich", "demo_verify": True}
    monkeypatch.setattr(users_router, "_send_auth_email", lambda *a: None)
    for dev, expected in ((True, "verified"), (False, "pending")):
        monkeypatch.setattr(users_router, "settings", dataclasses.replace(users_router.settings, dev_login=dev))
        name = "sunflower" if dev else "quarrymill"
        r = client.post("/auth/charity/register", json=body(name))
        assert r.status_code == 200
        h = {"Authorization": f"Bearer {r.json()['access_token']}"}
        assert client.get("/me/charity", headers=h).json()["verification_status"] == expected


def test_email_server_alone_does_not_require_confirmation(client, monkeypatch):
    import dataclasses

    from app.modules.users import router as users_router

    monkeypatch.setattr(
        users_router, "settings",
        dataclasses.replace(users_router.settings, dev_login=False, smtp_host="smtp.test", require_email_verification=False),
    )
    monkeypatch.setattr(users_router, "_send_auth_email", lambda *a: (_ for _ in ()).throw(AssertionError("no mail expected")))
    registered = client.post("/auth/email/register", json={"name": "Mail Ada", "email": "m@example.com", "password": "correct horse"})
    assert registered.status_code == 200
    assert client.post("/auth/email/login", json={"email": "m@example.com", "password": "correct horse"}).status_code == 200


def test_confirmation_mail_contains_a_working_link(client, monkeypatch):
    import dataclasses
    import re

    from app.modules.users import router as users_router

    monkeypatch.setattr(
        users_router, "settings",
        dataclasses.replace(users_router.settings, dev_login=False, smtp_host="smtp.test", require_email_verification=True,
                            public_base_url="https://api.example"),
    )
    sent = []
    monkeypatch.setattr(users_router, "_send_auth_email", lambda r, s, b, raw: sent.append(b))
    registered = client.post("/auth/email/register", json={"name": "Link Ada", "email": "l@example.com", "password": "correct horse"})
    assert registered.status_code == 200
    assert registered.json() == {"access_token": None, "user_id": None, "verification_required": True}
    assert client.post("/auth/email/login", json={"email": "l@example.com", "password": "correct horse"}).status_code == 403
    link = re.search(r"https://api\.example(/auth/email/confirm\?token=\S+)", sent[0]).group(1)
    page = client.get(link)
    assert page.status_code == 200 and "Confirm email" in page.text
    # opening the page does not use up the token; the button does
    token = link.split("token=")[1]
    assert client.post("/auth/email/verify", json={"token": token}).status_code == 200
    assert client.post("/auth/email/login", json={"email": "l@example.com", "password": "correct horse"}).status_code == 200


def test_charity_confirms_email_before_login_and_gets_badge(client, monkeypatch):
    import dataclasses

    from app.modules.users import charity_trust, router as users_router

    monkeypatch.setattr(
        users_router, "settings",
        dataclasses.replace(users_router.settings, dev_login=False, charity_demo_code=None, smtp_host="smtp.test",
                            require_email_verification=True),
    )
    tokens = []
    monkeypatch.setattr(users_router, "_send_auth_email", lambda r, s, b, raw: tokens.append(raw))
    r = _register(client, "info@dm-help.example", "https://www.dm-help.example")
    assert r.status_code == 200 and r.json()["verification_required"] is True and r.json()["access_token"] is None
    login = {"email": "info@dm-help.example", "password": "correct horse"}
    assert client.post("/auth/email/login", json=login).status_code == 403
    assert client.post("/auth/email/verify", json={"token": tokens[0]}).status_code == 200
    headers = _auth(client.post("/auth/email/login", json=login))
    proof = client.get("/me/charity", headers=headers).json()["proof_token"]
    monkeypatch.setattr(charity_trust, "fetch_proof", lambda host: proof)
    out = client.post("/me/charity/check-website", headers=headers).json()
    assert out["verification_status"] == "verified" and out["email_confirmed"]
