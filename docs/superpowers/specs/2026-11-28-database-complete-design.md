# Complete the database (V2): design

## Intent
The app helps people in a neighbourhood meet, help each other and start charity projects, against loneliness.
V1 has the base tables. This makes the schema cover the whole diagram: skill sharing, resource sharing, photos,
impact tags and roles, plus the safety rules a real app needs (deleting accounts, indexes).

## Decisions from the conversation (the user's)
- **Skills and resources reuse the events table.** A skill or resource post has the same attributes as an event
  (name, description, optional date, place, pictures, status, type, organizer, participants, chat).
  Added: a `kind` (event / skill / resource) and a `direction` (offer / request; events have none).
  Skill sharing: someone posts what they need, others answer, the poster accepts. Resource sharing works both
  ways: people offer or request.
- **Optional capacity** on a post: how many accepted people it takes. Empty means no limit.
- **Photos** are added when creating an event/post/news item, and participants add more afterwards.
- **Impact** is a set of tags (environment, accessibility, ...), filterable. Attached to posts and communities.
- **A community's area is a point plus a radius.** Official areas (Stadtteil, Gemeinde, several Gemeinden,
  with real outlines from OpenStreetMap) are a later phase and are not part of this work.
- **Anyone can join anything.** Distance only decides what is recommended (nearest first), never who may join.
- Phase order: point + radius first.

## Goals
- A V2 Flyway migration adding the structures below, with the matching SQLAlchemy models.
- Deleting a user account works without errors or orphaned data.
- Tests that prove the constraints (they run against the dev database in rolled-back transactions).
- Dev seed data so the app is not empty at a demo.

## Non-goals (this round)
- Areas with outlines (Stadtteil/Gemeinde), OpenStreetMap import.
- File upload endpoints and file storage (the database only stores a file key).
- New API endpoints or iOS screens for the new tables.

## Approaches considered
- **A. Reuse events for skills/resources (chosen).** One feed, one chat, existing join/leave code. Cost: the table
  holds several kinds of post, and screens filter by `kind`.
- B. Separate skills and resources tables: copies everything events already have. Rejected.

## Schema changes (V2)
- `events`: add `kind` (`event`|`skill`|`resource`, default `event`), `direction` (`offer`|`request`, null for
  events), `capacity` (int > 0, null = no limit). Extend `status` with `open` and `done`
  (events keep planned/took_place/cancelled; skill/resource posts use open/done/cancelled).
  Check: events have no direction; skill and resource posts must have one.
- `event_participants`: add `status` (`pending`|`accepted`, default `accepted`). Plain event joins are accepted
  straight away; answers to skill/resource posts start `pending` until the poster accepts (app rule).
- `memberships`: add `role` (`member`|`admin`, default `member`); the creator is `admin`.
- `photos`: `id`, `event_id` or `news_id` (exactly one), `uploaded_by`, `storage_key`, `content_type`,
  `created_at`. The `pictures text[]` columns on `events` and `news` are dropped (they hold no data yet).
- `impact_tags` (`id`, unique `slug`, `name`), `event_impact_tags`, `community_impact_tags`
  (many-to-many). Seeded: environment, accessibility, loneliness and social connection, education, health,
  food and sharing, culture, mobility.
- Deleting a user: `created_by` and `messages.user_id` become nullable, `ON DELETE SET NULL`;
  memberships, participants and photos by that user are removed or kept (photos: `SET NULL`).
- Indexes for the obvious lists: memberships(user_id), event_participants(user_id), events(community_id, starts_at),
  events(kind), news(community_id, created_at), messages(chat_id, created_at), GiST on events.location,
  unique chat per event and per community.
- `CHECK radius_m > 0` and `radius_m <= 100000` (the API already enforces it).
- `users.location` is dropped: see "My calls".

## My calls (the user has not answered these)
- **No home location is stored.** The app uses the phone's current location when searching. A lonely person's
  home address is sensitive, and nothing needs it yet. Cost if wrong: re-add a nullable column in a later migration.
- `capacity` counts accepted people only (not pending answers).
- Seed data is a dev-only SQL file (`db/seed/dev.sql`) run by a separate command, never as a migration.
- Existing V1 data is empty, so V2 can drop and reshape columns without a data migration.

## Left to the builder
Exact constraint and index names, the seed content (a few communities around Neubiberg and Munich, posts of each
kind, with tags), how the seed command is wired.
