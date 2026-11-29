"""End-to-end smoke test: walks the app's main flow over HTTP against a running backend.

Two fresh dev users (POST /auth/dev, so the backend needs DEV_LOGIN=1, as the local compose stack has)
create and join a community, an event, a need and an offer, chat, post the event with impact and react.

Run:  uv run --project backend python scripts/smoke.py          (default http://localhost:8000)
      API_BASE_URL=http://host:8000 uv run --project backend python scripts/smoke.py
"""

import os
import sys
import uuid

import httpx

BASE = os.environ.get("API_BASE_URL", "http://localhost:8000").rstrip("/")
api = httpx.Client(base_url=BASE, timeout=15)


def call(method: str, path: str, token: str | None = None, expect: int = 200, **kwargs):
    headers = {"Authorization": f"Bearer {token}"} if token else {}
    resp = api.request(method, path, headers=headers, **kwargs)
    if resp.status_code != expect:
        sys.exit(f"FAIL {method} {path}: expected {expect}, got {resp.status_code}: {resp.text}")
    return resp.json() if resp.content else None


def step(text: str) -> None:
    print(f"  ok  {text}")


def login(name: str) -> tuple[str, str]:
    body = call("POST", "/auth/dev", json={"name": name})
    return body["access_token"], body["user_id"]


def main() -> None:
    print(f"Smoke test against {BASE}")
    call("GET", "/health")
    run = uuid.uuid4().hex[:6]
    ada, ada_id = login(f"Smoke Ada {run}")
    bob, bob_id = login(f"Smoke Bob {run}")
    assert call("GET", "/me", ada)["id"] == ada_id
    step("dev login for two users, /me")

    tags = {t["slug"] for t in call("GET", "/impact-tags")}
    assert {"litter-bags", "km-run", "donations"} <= tags
    step("impact tags")

    community = call("POST", "/communities", ada, expect=201, json={
        "name": f"Smoke Garden {run}", "kind": "interest", "lat": 48.1965, "lon": 11.6105, "radius_m": 1500,
    })
    nearby = call("GET", "/communities/nearby", bob, params={"lat": 48.196, "lon": 11.61, "max_km": 5})
    assert community["id"] in {c["id"] for c in nearby}
    call("POST", f"/communities/{community['id']}/join", bob, expect=204)
    assert community["id"] in {c["id"] for c in call("GET", "/me/communities", bob)}
    step("create community, find it nearby, join, list my communities")

    square = {"type": "Polygon", "coordinates": [[[11.6, 48.2], [11.7, 48.2], [11.7, 48.3], [11.6, 48.3], [11.6, 48.2]]]}
    city = call("POST", "/communities", ada, expect=201, json={
        "name": f"Smoke District {run}", "kind": "neighborhood", "lat": 48.25, "lon": 11.65,
        "radius_m": 4000, "boundary": square,
    })
    assert city["boundary"] == square
    call("POST", f"/communities/{city['id']}/join", bob, expect=204)
    call("PATCH", f"/communities/{city['id']}", bob, expect=403, json={"name": "Nope"})
    call("PATCH", f"/communities/{city['id']}/members/{bob_id}", ada, json={"role": "admin"})
    assert call("PATCH", f"/communities/{city['id']}", bob, json={"name": "Renamed"})["name"] == "Renamed"
    assert [m["role"] for m in call("GET", f"/communities/{city['id']}/members", bob)] == ["admin", "admin"]
    call("DELETE", f"/communities/{city['id']}/members/{bob_id}", ada, expect=204)
    call("DELETE", f"/communities/{city['id']}", ada, expect=204)
    step("community with outline: edit, promote, members list, remove, delete")

    event = call("POST", f"/communities/{community['id']}/events", ada, expect=201, json={
        "kind": "event", "name": "Smoke clean-up", "type": "cleanup", "place": "Main entrance",
        "starts_at": "2030-05-01T10:00:00Z", "lat": 48.197, "lon": 11.611,
    })
    call("POST", f"/events/{event['id']}/join", bob, expect=204)
    mine = {e["id"]: e for e in call("GET", "/events", bob, params={"kind": "event"})}
    assert bob_id in {p["id"] for p in mine[event["id"]]["participants"]}
    step("create event, join it, list my events")

    edited = call("PATCH", f"/events/{event['id']}", ada, json={"name": "Smoke clean-up (edited)", "capacity": 4})
    assert edited["name"].endswith("(edited)") and edited["spots_left"] == 3
    reminded = call("POST", f"/events/{event['id']}/reminder", ada, json={"message": "Join us!"})
    assert reminded["reminder_at"] and reminded["reminder_message"] == "Join us!"
    assert event["id"] in {e["id"] for e in call("GET", "/news", bob)}
    call("PATCH", f"/events/{event['id']}", bob, expect=403, json={"name": "nope"})
    call("DELETE", f"/events/{event['id']}/reminder", ada, expect=204)
    assert event["id"] not in {e["id"] for e in call("GET", "/news", bob)}
    step("edit event, call for people: reminder card in the newsfeed, remove it")

    chat_id = event["chat_id"]
    call("POST", f"/chats/{chat_id}/messages", bob, expect=201, json={"text": "I'll bring gloves"})
    chats = {c["id"]: c for c in call("GET", "/chats", ada)}
    assert chats[chat_id]["unread"] == 1
    assert [m["text"] for m in call("GET", f"/chats/{chat_id}/messages", ada)] == ["I'll bring gloves"]
    call("POST", f"/chats/{chat_id}/read", ada, expect=204)
    assert {c["id"]: c for c in call("GET", "/chats", ada)}[chat_id]["unread"] == 0
    call("POST", f"/chats/{community['chat_id']}/messages", ada, expect=201, json={"text": "Welcome!"})
    step("event group chat: message, unread count, read marker; community chat message")

    call("PATCH", f"/events/{event['id']}/status", ada, json={"status": "took_place"})
    posted = call("POST", f"/events/{event['id']}/post", ada, json={
        "caption": "9 bags in one morning", "story": "Thanks everyone!",
        "impacts": [{"tag": "litter-bags", "amount": 9}],
    })
    assert posted["posted_at"]
    reposted = call("PATCH", f"/events/{event['id']}/post", ada, json={
        "caption": "9 bags, edited", "story": "Thanks everyone!", "impacts": [{"tag": "litter-bags", "amount": 9}],
    })
    assert reposted["caption"].endswith("edited") and reposted["posted_at"] == posted["posted_at"]
    assert event["id"] in {e["id"] for e in call("GET", "/news", bob)}
    call("PUT", f"/events/{event['id']}/reactions/party", bob, expect=204)
    reacted = call("GET", f"/events/{event['id']}", bob)
    assert reacted["reactions"] == {"party": 1} and reacted["my_reactions"] == ["party"]
    impact = call("GET", f"/communities/{community['id']}", bob)["impact"]
    assert impact == [{"slug": "litter-bags", "name": "Litter collected", "unit": "bags of litter", "amount": 9.0}]
    step("mark took place, post to newsfeed with impact, react, community impact total")

    need = call("POST", f"/communities/{community['id']}/events", ada, expect=201, json={
        "kind": "need", "name": "Food for the food bank", "type": "care", "place": "Community center",
    })
    call("POST", f"/events/{need['id']}/join", bob, expect=204)
    assert need["status"] == "open"
    step("create a need, answer it")

    offer = call("POST", f"/communities/{community['id']}/events", bob, expect=201, json={
        "kind": "offer", "name": "Winter jacket", "type": "other", "capacity": 1,
    })
    call("POST", f"/events/{offer['id']}/join", ada, expect=204)
    carol, _ = login(f"Smoke Carol {run}")
    call("POST", f"/communities/{community['id']}/join", carol, expect=204)
    call("POST", f"/events/{offer['id']}/join", carol, expect=409)
    step("create an offer (capacity 1), claim it, a second claim is refused")

    direct = call("POST", "/chats/direct", ada, json={"user_id": bob_id})
    call("POST", f"/chats/{direct['id']}/messages", ada, expect=201, json={"text": "When can I pick it up?"})
    bobs = {c["id"]: c for c in call("GET", "/chats", bob)}
    assert bobs[direct["id"]]["kind"] == "direct" and bobs[direct["id"]]["unread"] == 1
    assert call("POST", "/chats/direct", bob, json={"user_id": ada_id})["id"] == direct["id"]
    step("private chat with the offer's owner")

    jpeg = b"\xff\xd8\xff\xe0" + b"\x00" * 256
    photo = call("POST", f"/events/{event['id']}/photos", bob, expect=201,
                 files={"file": ("p.jpg", jpeg, "image/jpeg")}, data={"width": 1600, "height": 1200})
    for _ in range(2):
        call("POST", f"/events/{offer['id']}/photos", bob, expect=201, files={"file": ("p.jpg", jpeg, "image/jpeg")})
    assert [p["id"] for p in call("GET", f"/events/{event['id']}", ada)["photos"]] == [photo["id"]]
    assert len(call("GET", f"/events/{offer['id']}", ada)["photos"]) == 2
    served = httpx.get(photo["url"], timeout=15)
    assert served.status_code == 200 and served.content == jpeg, f"photo URL not served: {photo['url']}"
    call("DELETE", f"/photos/{photo['id']}", ada, expect=204)
    step("upload photos to an event and an offer, load one by its URL, the organizer deletes it")

    print("Smoke test passed")


if __name__ == "__main__":
    main()
