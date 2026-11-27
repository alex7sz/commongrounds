# Community App Rough Setup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A runnable monorepo: Postgres/PostGIS with Flyway migrations, a FastAPI backend with Sign in with Apple auth, communities (incl. nearby search) and events, stub modules for the rest, and a SwiftUI app skeleton.

**Architecture:** Modular FastAPI monolith, one package per diagram box under `backend/app/modules/`. Plain-SQL Flyway migrations are the source of truth for the schema; SQLAlchemy 2.0 (sync, psycopg 3) models are hand-written to match. The iOS app mirrors the diagram components as feature folders.

**Tech Stack:** Python 3.12, uv, FastAPI, SQLAlchemy 2.0, psycopg 3, PyJWT[crypto], pytest, httpx; Postgres 16 + PostGIS (`postgis/postgis:16-3.4`), Flyway (`flyway/flyway:10`), Docker Compose; Swift/SwiftUI (Xcode).

**Spec:** `docs/superpowers/specs/2026-11-28-community-app-design.md`

## Global Constraints

- Monorepo layout exactly: `ios/`, `backend/`, `db/migrations/`, `docker-compose.yml`, `docs/`.
- Auth is Sign in with Apple only; the backend issues its own JWTs. No Keycloak, no Google login.
- Migrations are plain Flyway SQL named `V<n>__<name>.sql` in `db/migrations/`. No ORM autogenerate.
- Postgres uses PostGIS; locations are `geography(Point, 4326)`.
- Backend modules: `communities`, `events`, `news`, `skills`, `resources`, `chat`, each with `router.py`, `models.py`, `schemas.py`.
- Chat is polling only (no WebSockets) for now.
- First migration leaves out "impact" and "Stadtteile" (open questions in the diagram).
- Never commit secrets. Apple bundle ID and JWT secret come from environment variables (`.env`, git-ignored; `.env.example` committed).

## Review Focus

- Nearby search with a coordinate outside lat -90..90 / lon -180..180 returns 422, not a 500 from PostGIS.
- Joining a community twice does not error or create a duplicate membership (idempotent 200/204).
- A request with a missing, expired or tampered JWT gets 401, never a 500.
- Creating an event in a community the user is not a member of is rejected with 403.
- An Apple identity token with the wrong audience (bundle ID) or expired is rejected with 401.

---

### Task 1: Repo skeleton and database

**Files:**
- Create: `.gitignore`, `.env.example`, `README.md`, `docker-compose.yml`
- Create: `db/migrations/V1__init.sql`

**Interfaces:**
- Produces: tables `users(id uuid pk, apple_sub text unique not null, name text, location geography(Point,4326), created_at timestamptz)`, `communities(id uuid pk, name text not null, description text, location geography(Point,4326) not null, radius_m int not null, created_by uuid fk users, created_at)`, `memberships(community_id, user_id, joined_at, pk(community_id,user_id))`, `events(id uuid pk, community_id fk, name text not null, description text, starts_at timestamptz null, location geography(Point,4326), pictures text[] default '{}', status text check in ('planned','took_place','cancelled') default 'planned', type text, created_by fk users, created_at)`, `event_participants(event_id, user_id, role text check in ('organizer','participant'), pk(event_id,user_id))`, `news(id uuid pk, community_id fk, name text not null, topic text, pictures text[] default '{}', created_at)`, `chats(id uuid pk, event_id fk null, community_id fk null, check exactly one is set)`, `messages(id uuid pk, chat_id fk, user_id fk, text text not null, created_at)`; a GiST index on `communities.location`. Skill and resource tables are not in V1 (added when those modules are built).
- Produces: `docker compose up -d db flyway` yields a migrated database at `postgresql://app:app@localhost:5432/app`.

- [ ] **Step 1:** Write `docker-compose.yml` with services `db` (postgis image, user/password/db `app`, healthcheck via `pg_isready`, port 5432) and `flyway` (depends on `db` healthy, mounts `./db/migrations` to `/flyway/sql`, command `migrate`). Backend service is added in Task 2.
- [ ] **Step 2:** Write `V1__init.sql` per the Interfaces block, starting with `CREATE EXTENSION IF NOT EXISTS postgis; CREATE EXTENSION IF NOT EXISTS pgcrypto;` and using `gen_random_uuid()` defaults.
- [ ] **Step 3:** Run `docker compose up -d db flyway && docker compose logs flyway`. Expected: "Successfully applied 1 migration".
- [ ] **Step 4:** Verify with `docker compose exec db psql -U app -c '\dt'`. Expected: the 8 tables listed.
- [ ] **Step 5:** Write `.gitignore` (Python, Xcode, `.env`), `.env.example` (`DATABASE_URL`, `JWT_SECRET`, `APPLE_BUNDLE_ID`), and a short `README.md` (how to start the stack and run tests). Commit: `git commit -m "feat: repo skeleton, compose and initial schema"`.

---

### Task 2: Backend core and health check

**Files:**
- Create: `backend/pyproject.toml`, `backend/app/__init__.py`, `backend/app/main.py`, `backend/app/core/config.py`, `backend/app/core/db.py`, `backend/Dockerfile`
- Create: `backend/tests/conftest.py`, `backend/tests/test_health.py`
- Modify: `docker-compose.yml` (add `backend` service)

**Interfaces:**
- Produces: `core.config.settings` (fields `database_url: str`, `jwt_secret: str`, `apple_bundle_id: str`, read from env); `core.db.get_session() -> Iterator[Session]` FastAPI dependency; `core.db.Base` (SQLAlchemy `DeclarativeBase`); `app.main.app: FastAPI`; pytest fixture `client: TestClient` and fixture `db: Session` that wraps each test in a rolled-back transaction.

- [ ] **Step 1:** Write the failing test `test_health.py::test_health_returns_ok` asserting `client.get("/health").json() == {"status": "ok"}` and status 200.
- [ ] **Step 2:** Run `cd backend && uv run pytest tests/test_health.py -v`. Expected: FAIL (no app).
- [ ] **Step 3:** Create the `pyproject.toml` with the stack dependencies and implement `settings`, `get_session`, `Base`, and `app` with `GET /health`. Use a sync SQLAlchemy engine on the psycopg 3 driver (`postgresql+psycopg://`).
- [ ] **Step 4:** Run the test again. Expected: PASS. Tests run against the compose Postgres (`DATABASE_URL` from `.env`).
- [ ] **Step 5:** Add the `backend` service to compose (builds `backend/Dockerfile`, runs `uvicorn app.main:app --host 0.0.0.0`, depends on `flyway` completed). Verify `curl localhost:8000/health`. Commit: `feat: backend core and health endpoint`.

---

### Task 3: Sign in with Apple and JWTs

**Files:**
- Create: `backend/app/core/auth.py`, `backend/app/modules/users/{__init__,models,schemas,router}.py`
- Modify: `backend/app/main.py` (include users router)
- Test: `backend/tests/test_auth.py`

**Interfaces:**
- Consumes: `get_session`, `settings`, `Base` from Task 2.
- Produces: `auth.verify_apple_token(identity_token: str) -> AppleClaims` (fields `sub: str`, `email: str | None`); raises `AuthError` for bad signature, expiry or audience. Fetches Apple keys from `https://appleid.apple.com/auth/keys`, cached in memory. `auth.create_access_token(user_id: UUID) -> str` (HS256, 7-day expiry). `auth.current_user(...) -> User` FastAPI dependency (reads `Authorization: Bearer`, 401 on any failure). `users.models.User` mapped to `users`. `POST /auth/apple` body `{identity_token: str, name: str | None}` returns `{access_token: str, user_id: UUID}`, creating the user on first login. `GET /me` returns the current user.

- [ ] **Step 1:** Write failing tests in `test_auth.py`, replacing `auth.verify_apple_token` via monkeypatch: `test_first_login_creates_user_and_returns_token`, `test_second_login_same_sub_returns_same_user_id`, `test_me_with_token_returns_user`, `test_me_without_token_is_401`, `test_me_with_tampered_token_is_401`, `test_me_with_expired_token_is_401`, `test_apple_token_wrong_audience_is_401` (the last calls the real `verify_apple_token` with a locally signed RS256 token whose `aud` is not `settings.apple_bundle_id`, with the key fetch patched to return the matching test public key).
- [ ] **Step 2:** Run `uv run pytest tests/test_auth.py -v`. Expected: FAIL.
- [ ] **Step 3:** Implement the interfaces above with PyJWT (`jwt.PyJWKClient`-style key lookup by `kid`; `AuthError` mapped to a 401 response).
- [ ] **Step 4:** Run the tests. Expected: all PASS.
- [ ] **Step 5:** Commit: `feat: sign in with apple and jwt auth`.

---

### Task 4: Communities with nearby search

**Files:**
- Create: `backend/app/modules/communities/{__init__,models,schemas,router}.py`
- Modify: `backend/app/main.py`
- Test: `backend/tests/test_communities.py`

**Interfaces:**
- Consumes: `current_user`, `get_session`, `User`.
- Produces: models `Community`, `Membership`. Endpoints (all require auth):
  - `POST /communities` body `{name, description?, lat, lon, radius_m}` creates it and makes the creator a member; returns the community with `id`.
  - `GET /communities/nearby?lat=&lon=&max_km=25` returns communities whose centre is within `max_km` of the point, nearest first, each with `distance_km: float` and `member_count: int`. Uses `ST_DWithin` and `ST_Distance` on the geography column.
  - `POST /communities/{id}/join` and `POST /communities/{id}/leave`, both idempotent (204). Unknown id gives 404.
  - `GET /communities/{id}` returns detail, 404 if missing.

- [ ] **Step 1:** Write failing tests: `test_create_makes_creator_member`, `test_nearby_orders_by_distance_and_excludes_far` (three communities in Munich, Augsburg, Berlin; query at Munich with `max_km=100` returns Munich then Augsburg), `test_nearby_rejects_invalid_coordinates_with_422` (lat=91), `test_join_twice_is_idempotent`, `test_leave_when_not_member_is_204`, `test_join_unknown_community_404`, `test_endpoints_require_auth`.
- [ ] **Step 2:** Run `uv run pytest tests/test_communities.py -v`. Expected: FAIL.
- [ ] **Step 3:** Implement models, schemas (Pydantic bounds `-90..90`, `-180..180`, `radius_m > 0`) and router. Join uses `INSERT ... ON CONFLICT DO NOTHING`.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit: `feat: communities with nearby search`.

---

### Task 5: Events

**Files:**
- Create: `backend/app/modules/events/{__init__,models,schemas,router}.py`
- Modify: `backend/app/main.py`
- Test: `backend/tests/test_events.py`

**Interfaces:**
- Consumes: `current_user`, `Community`, `Membership`.
- Produces: models `Event`, `EventParticipant`. Endpoints (auth required):
  - `POST /communities/{id}/events` body `{name, description?, starts_at?, lat?, lon?, type?}`; the creator becomes `organizer`. Non-members get 403.
  - `GET /communities/{id}/events` lists a community's events by `starts_at` (events without a date last).
  - `POST /events/{id}/join` and `POST /events/{id}/leave` (idempotent, 204; only members of the event's community may join, else 403; the organizer cannot leave, 409).
  - `PATCH /events/{id}/status` body `{status: "planned"|"took_place"|"cancelled"}`, organizer only (403 otherwise).

- [ ] **Step 1:** Write failing tests: `test_member_can_create_event_and_is_organizer`, `test_non_member_create_event_403`, `test_event_without_date_sorts_last`, `test_join_twice_idempotent`, `test_non_member_join_403`, `test_organizer_cannot_leave_409`, `test_only_organizer_changes_status`, `test_invalid_status_422`.
- [ ] **Step 2:** Run `uv run pytest tests/test_events.py -v`. Expected: FAIL.
- [ ] **Step 3:** Implement models, schemas and router.
- [ ] **Step 4:** Run the whole suite `uv run pytest -v`. Expected: all PASS.
- [ ] **Step 5:** Commit: `feat: events`.

---

### Task 6: Stub modules for news, skills, resources, chat

**Files:**
- Create: `backend/app/modules/{news,skills,resources,chat}/{__init__,router,models,schemas}.py`
- Modify: `backend/app/main.py`
- Test: `backend/tests/test_stub_modules.py`

**Interfaces:**
- Produces: each module exposes `router: APIRouter` with prefix `/news`, `/skills`, `/resources`, `/chat` and a single `GET /` that returns `[]` for auth'd users. `news.models.News` and `chat.models.{Chat, Message}` map the existing V1 tables; `skills` and `resources` models are empty placeholders with a comment to add their migration when built.

- [ ] **Step 1:** Write the failing test `test_stub_routes_return_empty_list` parametrized over the four prefixes, asserting 200 and `[]` with auth and 401 without.
- [ ] **Step 2:** Run it. Expected: FAIL (404).
- [ ] **Step 3:** Implement the stubs and include the routers in `main.py`.
- [ ] **Step 4:** Run the full suite. Expected: all PASS.
- [ ] **Step 5:** Commit: `feat: stub modules for news, skills, resources, chat`.

---

### Task 7: SwiftUI app skeleton

**Files:**
- Create: `ios/CommunityApp.xcodeproj` (or an Xcode-generated project), `ios/CommunityApp/CommunityAppApp.swift`, `ios/CommunityApp/Core/APIClient.swift`, `ios/CommunityApp/Core/AuthStore.swift`, `ios/CommunityApp/Features/{Login,Communities,Events,Newsfeed,Skills,Resources,Chats}/…View.swift`, `ios/CommunityAppTests/APIClientTests.swift`

**Interfaces:**
- Produces: `APIClient` (`init(baseURL: URL, tokenProvider: () -> String?)`, `func request<T: Decodable>(_ path: String, method: String, body: Encodable?) async throws -> T`, adding the bearer token when present). `AuthStore` (`@Observable`, `isLoggedIn: Bool`, `signIn(identityToken: String, name: String?) async throws`, stores the access token in the Keychain). Root view shows `LoginView` (with `SignInWithAppleButton`) when logged out, otherwise a `TabView` with Communities, Events, Newsfeed, Skills, Resources, Chats; the last four are placeholder views. `CommunitiesView` has a nearby list and a "+" button for create community.
- The user (not the agent) sets the team, bundle ID and the Sign in with Apple capability in Xcode with their developer account.

- [ ] **Step 1:** Create the Xcode project (SwiftUI, iOS 17+, tests included) and the folder structure.
- [ ] **Step 2:** Write the failing test `APIClientTests.testAddsBearerTokenWhenProvided` using a `URLProtocol` stub to capture the request, asserting the `Authorization: Bearer abc` header, and `testNoAuthHeaderWithoutToken`.
- [ ] **Step 3:** Implement `APIClient`, `AuthStore` and the views.
- [ ] **Step 4:** Run `xcodebuild test -scheme CommunityApp -destination 'platform=iOS Simulator,name=iPhone 15'`. Expected: tests pass and the app builds.
- [ ] **Step 5:** Commit: `feat: swiftui app skeleton`.

---

## Self-review notes

- Spec coverage: layout (T1, T2, T7), Apple auth (T3), PostGIS nearby (T4), diagram modules (T4, T5, T6), Flyway (T1), build order 1 and 2 implemented, 3 to 5 stubbed. The Apple developer account is deliberately left to the user in T7.
- The "skill matching" and "photo contribution" components exist only as the stub and `pictures` columns for now.
