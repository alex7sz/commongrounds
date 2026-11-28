import uuid

import pytest

from tests.helpers import make_user

# A spot away from the dev seed data, so these tests do not collide with demo communities.
LAT, LON = 47.2, 9.1


def _body(name, kind="interest", lat=LAT, lon=LON, **extra):
    return {"name": name, "kind": kind, "lat": lat, "lon": lon, "radius_m": 1000, **extra}


@pytest.fixture
def ada(db):
    return make_user(db, "Ada")[1]


def test_same_name_and_kind_nearby_is_409(client, ada):
    name = f"Runners {uuid.uuid4()}"
    assert client.post("/communities", json=_body(name), headers=ada).status_code == 201
    dup = client.post("/communities", json=_body(f"  {name.upper()} ", lat=LAT + 0.05), headers=ada)
    assert dup.status_code == 409
    assert "already exists" in dup.json()["detail"]


def test_same_name_far_away_or_other_kind_is_fine(client, ada):
    name = f"Runners {uuid.uuid4()}"
    assert client.post("/communities", json=_body(name), headers=ada).status_code == 201
    assert client.post("/communities", json=_body(name, lat=LAT + 1), headers=ada).status_code == 201  # ~111 km
    assert client.post("/communities", json=_body(name, kind="city"), headers=ada).status_code == 201


def test_different_interest_names_at_the_same_place_are_fine(client, ada):
    assert client.post("/communities", json=_body(f"Chess {uuid.uuid4()}"), headers=ada).status_code == 201
    assert client.post("/communities", json=_body(f"Knitting {uuid.uuid4()}"), headers=ada).status_code == 201


@pytest.mark.parametrize("kind", ["city", "neighborhood"])
def test_area_communities_with_the_same_center_are_409_even_with_another_name(client, ada, kind):
    assert client.post("/communities", json=_body(f"A {uuid.uuid4()}", kind=kind), headers=ada).status_code == 201
    r = client.post("/communities", json=_body(f"B {uuid.uuid4()}", kind=kind, lat=LAT + 0.002), headers=ada)  # ~220 m
    assert r.status_code == 409
    far = client.post("/communities", json=_body(f"C {uuid.uuid4()}", kind=kind, lat=LAT + 0.02), headers=ada)  # ~2 km
    assert far.status_code == 201


def test_rename_into_a_duplicate_is_409_but_description_edit_is_fine(client, ada):
    a = client.post("/communities", json=_body(f"One {uuid.uuid4()}"), headers=ada).json()
    b = client.post("/communities", json=_body(f"Two {uuid.uuid4()}"), headers=ada).json()
    url = f"/communities/{b['id']}"
    assert client.patch(url, json={"name": a["name"]}, headers=ada).status_code == 409
    assert client.patch(url, json={"name": b["name"], "description": "hi"}, headers=ada).status_code == 200
    assert client.patch(url, json={"name": f"Three {uuid.uuid4()}"}, headers=ada).status_code == 200


def test_moving_an_area_community_onto_another_is_409(client, ada):
    a = client.post("/communities", json=_body(f"A {uuid.uuid4()}", kind="neighborhood"), headers=ada).json()
    b = client.post("/communities", json=_body(f"B {uuid.uuid4()}", kind="neighborhood", lat=LAT + 0.5), headers=ada).json()
    r = client.patch(f"/communities/{b['id']}", json={"lat": a["lat"], "lon": a["lon"]}, headers=ada)
    assert r.status_code == 409
