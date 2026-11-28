# Complete the Database (V2) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a V2 Flyway migration (kind/direction/capacity on events, participant status, membership roles, photos, impact tags, safe user deletion, indexes), keep the backend models in sync, and add dev seed data.

**Architecture:** SQL-first. `db/migrations/V2__complete_schema.sql` is the source of truth; hand-written SQLAlchemy models and the existing raw-SQL routers are adjusted to match. Tests run against the compose Postgres inside rolled-back transactions (existing `db` fixture) and use raw SQL to prove constraints.

**Tech Stack:** Postgres 16 + PostGIS, Flyway 10, Python 3.12, FastAPI, SQLAlchemy 2.0 (psycopg 3), pytest.

**Spec:** `docs/superpowers/specs/2026-11-28-database-complete-design.md`

## Global Constraints

- Migrations are plain Flyway SQL named `V<n>__<name>.sql` in `db/migrations/`; never edit `V1__init.sql`.
- Locations stay `geography(Point, 4326)`.
- No home location stored: `users.location` is dropped.
- Skills and resources reuse the `events` table (`kind` in `event|skill|resource`, `direction` in `offer|request`, `capacity` optional > 0).
- Community area is point + radius only; no `areas` table in this plan.
- Seed data lives in `db/seed/dev.sql`, never in a migration.
- Existing API behaviour and the 49 existing backend tests must keep passing.
- Test database: host port may differ (`DB_PORT`); tests run with `DATABASE_URL=postgresql+psycopg://app:app@localhost:<DB_PORT>/app uv run pytest` from `backend/`. Apply migrations with `docker compose up -d flyway` (from the repo root) before running tests.
- Never commit secrets or `.env`.

## Review Focus

- Deleting a user who created a community, an event and a message, and who is a member and participant, succeeds; their posts and messages stay with a null author.
- A `skill`/`resource` post with no `direction` is rejected; an `event` with a `direction` is rejected.
- `capacity` of 0 or a negative number is rejected; `capacity` NULL is accepted.
- A photo with both or neither of `event_id`/`news_id` is rejected; a second chat for the same event or community is rejected.
- Creating a community through the API makes the creator an `admin` member; joining makes a `member`.
- Running the seed file twice does not duplicate rows or fail.

---

### Task 1: V2 migration and constraint tests

**Files:**
- Create: `db/migrations/V2__complete_schema.sql`
- Test: `backend/tests/test_schema_v2.py`

**Interfaces:**
- Produces (schema): `events.kind text NOT NULL DEFAULT 'event' CHECK in ('event','skill','resource')`; `events.direction text NULL CHECK in ('offer','request')`; `events.capacity int NULL CHECK (capacity > 0)`; table check `events_direction_matches_kind`: `(kind = 'event' AND direction IS NULL) OR (kind <> 'event' AND direction IS NOT NULL)`; `events.status` check extended to `planned, took_place, cancelled, open, done`; `event_participants.status text NOT NULL DEFAULT 'accepted' CHECK in ('pending','accepted')`; `memberships.role text NOT NULL DEFAULT 'member' CHECK in ('member','admin')`; `photos(id uuid pk default gen_random_uuid(), event_id uuid NULL fk events ON DELETE CASCADE, news_id uuid NULL fk news ON DELETE CASCADE, uploaded_by uuid NULL fk users ON DELETE SET NULL, storage_key text NOT NULL, content_type text NOT NULL, created_at timestamptz NOT NULL default now())` with a check that exactly one of `event_id`/`news_id` is set; `impact_tags(id uuid pk default gen_random_uuid(), slug text UNIQUE NOT NULL, name text NOT NULL)` seeded with slugs `environment, accessibility, social-connection, education, health, food-sharing, culture, mobility`; `event_impact_tags(event_id fk ON DELETE CASCADE, tag_id fk ON DELETE CASCADE, pk both)`; `community_impact_tags(community_id, tag_id, pk both, same FKs)`; `events.pictures` and `news.pictures` and `users.location` dropped; `communities.created_by`, `events.created_by` use `ON DELETE SET NULL`; `messages.user_id` becomes nullable with `ON DELETE SET NULL`; unique indexes `chats_event_id_key` on `chats(event_id) WHERE event_id IS NOT NULL` and `chats_community_id_key` on `chats(community_id) WHERE community_id IS NOT NULL`; `CHECK (radius_m > 0 AND radius_m <= 100000)` on communities; indexes `memberships(user_id)`, `event_participants(user_id)`, `events(community_id, starts_at)`, `events(kind)`, `news(community_id, created_at)`, `messages(chat_id, created_at)`, GiST `events(location)`.

- [ ] **Step 1: Write the failing tests** in `backend/tests/test_schema_v2.py`, using the `db` fixture and `sqlalchemy.text` raw SQL with `pytest.raises(sqlalchemy.exc.IntegrityError)` for rejections (wrap each rejected statement in `db.begin_nested()` so the outer transaction survives). Helper functions `_user`, `_community`, `_event(kind, direction=None, capacity=None)` insert minimal rows and return ids. Tests, with these exact names and assertions:
  - `test_skill_post_without_direction_rejected`, `test_resource_post_without_direction_rejected`, `test_event_with_direction_rejected`, `test_skill_request_with_direction_accepted`.
  - `test_capacity_zero_rejected`, `test_capacity_negative_rejected`, `test_capacity_null_and_positive_accepted`.
  - `test_status_open_and_done_accepted_invalid_rejected`.
  - `test_participant_status_defaults_to_accepted_and_rejects_invalid`; `test_membership_role_defaults_to_member_and_rejects_invalid`.
  - `test_photo_needs_exactly_one_parent` (both set rejected, neither rejected, each alone accepted).
  - `test_impact_tags_seeded_with_eight_slugs` (the eight slugs above exist), `test_tag_link_tables_reject_duplicates`.
  - `test_second_chat_for_same_event_rejected`, `test_second_chat_for_same_community_rejected`.
  - `test_radius_bounds_enforced` (0 and 100001 rejected, 1 and 100000 accepted).
  - `test_pictures_columns_and_user_location_are_gone` (query `information_schema.columns`).
  - `test_deleting_user_keeps_their_content`: one user creates a community, an event (with organizer participant row and membership), a chat on the event with a message, and a photo; delete the user; assert the community, event, message and photo rows still exist with `created_by`/`user_id`/`uploaded_by` NULL, and the user's membership and participant rows are gone.
- [ ] **Step 2: Run to confirm they fail.** From `backend/`: `uv run pytest tests/test_schema_v2.py -v` (with `DATABASE_URL` for your port). Expected: FAIL (columns/tables missing).
- [ ] **Step 3: Write `V2__complete_schema.sql`** per the Interfaces block. Constraint rewrites on V1 tables must first drop the V1 constraints by their Postgres-generated names (look them up with `\d events` etc. or use `ALTER TABLE ... DROP CONSTRAINT IF EXISTS` with the names you find; do not edit V1). Order: drops/alters on existing tables, new tables, seed tags, indexes.
- [ ] **Step 4: Apply and verify.** From the repo root: `docker compose up -d flyway`, then `docker compose logs flyway` must show `Successfully applied 1 migration ... now at version v2`. Then run `uv run pytest tests/test_schema_v2.py -v` (all PASS) and the full suite `uv run pytest` (existing 49 plus the new ones PASS). If the full suite fails because routers or models reference dropped columns, do not fix them here: leave that for Task 2 and report which tests fail.
- [ ] **Step 5: Commit** `db/migrations/V2__complete_schema.sql` and `backend/tests/test_schema_v2.py`: `git commit -m "feat(db): V2 schema for posts, photos, impact tags, roles and safe user deletion"`.

---

### Task 2: Models and API follow the new schema

**Files:**
- Modify: `backend/app/modules/news/models.py` (remove `pictures`), `backend/app/modules/chat/models.py` (`Message.user_id` nullable, `ondelete="SET NULL"`), `backend/app/modules/communities/models.py` (`Membership.role`), `backend/app/modules/communities/router.py` (creator becomes admin), `backend/app/modules/events/models.py` (add `kind`, `direction`, `capacity`; `EventParticipant.status`)
- Create: `backend/app/modules/photos/__init__.py`, `backend/app/modules/photos/models.py` (`Photo`), `backend/app/modules/impact/__init__.py`, `backend/app/modules/impact/models.py` (`ImpactTag`, `EventImpactTag`, `CommunityImpactTag`)
- Modify: `backend/app/main.py` only if needed so the new model modules are imported (models must register on `Base.metadata`)
- Test: `backend/tests/test_communities.py` (add admin role test), `backend/tests/test_models_v2.py`

**Interfaces:**
- Consumes: the V2 schema from Task 1; `Base`, `db`/`client` fixtures, `create_access_token`.
- Produces: `Photo(id, event_id, news_id, uploaded_by, storage_key, content_type, created_at)`, `ImpactTag(id, slug, name)`, `EventImpactTag`, `CommunityImpactTag`; `Membership.role: Mapped[str]`; `Event.kind/direction/capacity`; `EventParticipant.status`.

- [ ] **Step 1: Write failing tests.** In `test_communities.py` add `test_creator_is_admin_and_joiner_is_member` (create via the API, then `SELECT role FROM memberships` for creator is `admin`; after a second user joins their role is `member`). In `test_models_v2.py` add `test_models_roundtrip`: insert a `Photo`, `ImpactTag` and a tag link through the ORM `db` session and read them back; add `test_orm_models_match_database_columns`, which for every mapped table in `Base.metadata` asserts each ORM column exists in `information_schema.columns` for that table (catches drift such as the dropped `pictures`).
- [ ] **Step 2: Run to confirm they fail**: `uv run pytest tests/test_communities.py tests/test_models_v2.py -v`. Expected: FAIL.
- [ ] **Step 3: Implement.** Update the models as listed (`Membership.role` default `member`; the communities `POST` inserts the creator's membership with role `admin`; the join endpoint keeps the default). Add the new model modules with `Mapped[...]` style matching existing modules. Do not add endpoints for photos or impact tags (non-goal).
- [ ] **Step 4: Run the full suite** `uv run pytest`. Expected: all PASS, output pristine.
- [ ] **Step 5: Commit**: `git commit -m "feat(backend): models follow V2 schema, community creator is admin"`.

---

### Task 3: Dev seed data

**Files:**
- Create: `db/seed/dev.sql`
- Modify: `README.md` (how to load the seed), `docker-compose.yml` only if you add a one-shot service/profile (optional; a documented `docker compose exec -T db psql ... < db/seed/dev.sql` command is enough)
- Test: `backend/tests/test_seed.py`

**Interfaces:**
- Consumes: the V2 schema.
- Produces: `db/seed/dev.sql`, idempotent (safe to run twice), inserting under fixed UUIDs with `ON CONFLICT DO NOTHING`: 3 seed users (`apple_sub` values `seed-user-1..3`), 4 communities (Neubiberg near Gymnasium Neubiberg at lat 48.0780 lon 11.6640 radius 800; Ottobrunn centre lat 48.0670 lon 11.6650 radius 1500; Munich Schwabing lat 48.1620 lon 11.5850 radius 1200; Munich Maxvorstadt lat 48.1500 lon 11.5700 radius 1000), memberships (creators as `admin`), at least 2 posts of each kind (`event`, `skill` request, `skill` offer, `resource` offer, `resource` request) spread across the communities with community and post impact tags from the seeded tags, 2 news items, and one pending and one accepted participant on a skill post.

- [ ] **Step 1: Write the failing test** `test_seed.py::test_seed_loads_and_is_idempotent`: read `db/seed/dev.sql`, execute it twice on the `db` session via `db.connection().exec_driver_sql(sql)`, and assert the counts (4 seed communities, posts of every kind and direction present, every seed community has at least one tag, exactly one pending and one accepted participant on the seed skill post) are identical after the second run; `test_seed_posts_satisfy_constraints` is covered because the inserts go through the V2 constraints.
- [ ] **Step 2: Run to confirm it fails** (file missing).
- [ ] **Step 3: Write `db/seed/dev.sql`** and the README section (command to load it and a note that it is for development only).
- [ ] **Step 4: Run** `uv run pytest tests/test_seed.py -v`, then the full suite. Expected: PASS. Also load the seed once into the real dev database and check `GET /communities/nearby?lat=48.0780&lon=11.6640&max_km=5` returns the Neubiberg community first (authenticate with a token for a seed user created through `create_access_token`, in a one-off script; do not commit the script).
- [ ] **Step 5: Commit**: `git commit -m "feat(db): dev seed data and README"`.

---

## Self-review notes

- Spec coverage: kind/direction/capacity, participant status, roles, photos, impact tags, safe deletion, indexes, radius check, dropped user location, seed: Tasks 1 to 3. Areas, upload endpoints, API/iOS for new tables: non-goals.
- Tasks 2 and 3 depend on Task 1's schema and on Flyway having applied V2 to the dev database.
