"""Small builders shared by the API tests."""
import uuid

from app.core.auth import create_access_token
from app.modules.users.models import User


def make_user(db, name="Ada"):
    user = User(apple_sub=f"sub-{uuid.uuid4()}", name=name)
    db.add(user)
    db.flush()
    return user, {"Authorization": f"Bearer {create_access_token(user.id)}"}


def make_community(client, headers, **body):
    # A unique interest group, so it never counts as a duplicate of seeded or earlier test communities.
    body = {"name": f"Test group {uuid.uuid4().hex[:8]}", "kind": "interest",
            "lat": 48.196, "lon": 11.61, "radius_m": 1800, **body}
    resp = client.post("/communities", json=body, headers=headers)
    assert resp.status_code == 201, resp.text
    return resp.json()


def join(client, community_id, headers):
    assert client.post(f"/communities/{community_id}/join", headers=headers).status_code == 204


def make_post(client, community_id, headers, **body):
    body.setdefault("name", "Clean-up")
    resp = client.post(f"/communities/{community_id}/events", json=body, headers=headers)
    assert resp.status_code == 201, resp.text
    return resp.json()
