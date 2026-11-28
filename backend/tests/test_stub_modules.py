import uuid

import pytest

from app.core.auth import create_access_token
from app.modules.users.models import User


@pytest.mark.parametrize("prefix", ["/news", "/skills", "/resources", "/chat"])
def test_stub_routes_return_empty_list(client, db, prefix):
    user = User(apple_sub=f"sub-{uuid.uuid4()}", name="Ada")
    db.add(user)
    db.flush()
    headers = {"Authorization": f"Bearer {create_access_token(user.id)}"}

    resp = client.get(f"{prefix}/", headers=headers)
    assert resp.status_code == 200
    assert resp.json() == []

    assert client.get(f"{prefix}/").status_code == 401
