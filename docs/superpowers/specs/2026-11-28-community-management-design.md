# Community location picker and management — design

Branch: `feature/community-location-picker`. Status: draft, awaiting approval.

## Intent and why
Today a new community is always created at `AppConfig.defaultLocation` (a `TODO(location)` in
`Store.createCommunity`), and after creation nobody can change anything. The creator is stored as `admin`
but the role has no effect. The user wants creating a community to be map-based and wants admins to be
able to manage what they created. The UI must be very easy and intuitive.

## Goals
1. Creating a community sets its location through a map.
   - **Interest**: drag a pin; a circle shows the radius; a slider changes the radius. Starts at the phone's
     location.
   - **City / neighborhood**: search a place name; the location is filled in automatically and the place's
     real outline (OpenStreetMap boundary) is shown, like the seeded communities. No circle, no radius slider.
2. Admins can edit a community: name, description, location/place, and radius (interest only).
3. Admins can manage members: list, remove a member, promote a member to admin, demote an admin
   (never the last one).
4. Admins can delete the community.
5. Non-admins see none of the admin controls.

## Non-goals
- Transferring ownership as a separate action (promote another admin, then leave, covers it).
- Banning/blocking removed members (they may rejoin; "anyone can join anything" stays).
- Moderating posts or chats inside a community.
- Changing a community's kind after creation (it decides the geometry model).
- Editing seeded communities' hard-coded outlines.

## Anti-goals
- A new community that silently lands at the default location.
- A destructive action (delete, remove member) without a confirmation.
- A city/neighborhood creation that fails because the outline lookup failed (must fall back to a pin).

## Constraints (from AGENTS.md and the code)
- Schema change = new Flyway file `V5__...sql`; update the hand-written SQLAlchemy models,
  `db/seed/dev.sql`, `backend/tests/test_seed.py`.
- API change = Pydantic schema, backend test, `scripts/smoke.py` if in the main flow, iOS wire types in
  `Core/Models.swift`, and `docs/agents/api.md`. New decisions go in `docs/agents/decisions.md`.
- iOS views only talk to `Store`; backend mapping lives in `Core/Backend.swift`. The mock (email preview)
  path must keep working. New Swift files must be added via `cd ios && xcodegen generate`.
- Never write to the cloud DB beyond the idempotent seed without asking; do not commit or push unless asked.
- Backend already accepts `lat`, `lon`, `radius_m` on `POST /communities`; `memberships.role`
  (`member`/`admin`) exists (V3); `memberships` and events etc. cascade on community delete.

## Approaches considered
- **Scope:** A) map picker only, B) + edit, C) + members + delete. **Chosen: C** (user's pick).
- **City/neighborhood geometry:**
  1. Pin only, auto-placed from Apple's place search. Simple, no outline.
  2. Real outline from OpenStreetMap, stored in the DB, with pin fallback. **Chosen: 2** (user's pick) —
     matches the look of seeded communities; costs a migration and a network dependency.

## Design

### Data
Migration `V5__community_boundary.sql`: add `communities.boundary jsonb NULL` — a simplified GeoJSON
Polygon/MultiPolygon (exterior rings only, simplified to a few hundred points at most). Null = no outline
(interest communities, fallback pins, seeded communities that use the app's hard-coded outline via `slug`).
`radius_m` stays NOT NULL; for city/neighborhood it is derived from the outline's extent (so
`/communities/nearby` and the finder keep working).

### Outline lookup
The iOS app searches places and fetches the boundary from OpenStreetMap Nominatim
(`polygon_geojson`, simplified) as the user picks a result, then sends the result to the backend in the
create/edit body (`boundary`). The backend validates shape and size (valid GeoJSON polygon type, point
count cap, body size cap) but does not call Nominatim itself. If the lookup fails or returns no polygon,
the app falls back to a pin with a derived radius and tells the user ("No outline found, using a pin").
Nominatim usage policy applies (identifying User-Agent, light use).

### API (all new/changed endpoints; admin = role `admin` in that community, else 403)
- `POST /communities`: body gains optional `boundary`. Response gains `boundary`.
- `PATCH /communities/{id}` (admin): partial update of `name`, `description`, `lat`, `lon`, `radius_m`,
  `boundary`. `kind` is not editable.
- `DELETE /communities/{id}` (admin): 204; cascades memberships, chat, events.
- `GET /communities/{id}/members` (members only): `[{user_id, name, role, joined_at}]`, admins first.
- `PATCH /communities/{id}/members/{user_id}` (admin) `{role}`: promote/demote. Refuses (409) to demote
  the last admin.
- `DELETE /communities/{id}/members/{user_id}` (admin): remove a member. Refuses (409) to remove the last
  admin; an admin leaving themselves uses the existing `/leave`, which must also refuse for the last admin
  while other members remain.

### iOS screens
- **Create / Edit community** (one screen, `CreateCommunityView` reused; edit pre-fills it). Order:
  type picker, then the map area, then name and description, then the button.
  - Interest: map with a fixed center pin; you pan the map under it; a circle follows the radius slider
    (0.5–10 km); starts on the phone's location.
  - City/neighborhood: a search field above the map; results list; picking one centers the map and draws
    the outline; the name field is pre-filled with the place name (editable).
  - Create is disabled until a location is chosen (no default location). If location permission is
    denied, the interest map starts at the default region and the user pans manually.
- **Community page** (the existing community detail/profile): admins see an "Edit" button and a
  "Members" row; "Delete community" at the bottom of Edit, behind a confirmation that names the community.
- **Members screen**: list with an "Admin" badge; admin swipes or taps a row for "Make admin / Remove admin /
  Remove from community", each confirmed.
- Mock path (email preview): the same screens work on local mock data without the network lookup
  (search uses MapKit local search only, results show a pin).
- Finder map draws a stored `boundary` like the hard-coded outlines; `Backend.community(from:)` decodes it
  into the same shape the finder already uses.

### Testing
Backend: pytest for each new endpoint including 403 for non-admin, 409 for last admin, boundary validation,
delete cascade. Seed and model-column tests updated. Smoke test extended with create-with-boundary and
a member role change. iOS: unit test for the boundary decoding/mapping; manual simulator check of create
(interest + city), edit, members, delete.

## Left to the builder
Exact Nominatim query parameters and simplification tolerance; the point-count and body-size caps; visual
styling within the existing `Theme`/`Components`; copy for confirmations and empty states.

## Calls I made (not discussed with the user)
- Boundary is stored as jsonb GeoJSON, not a PostGIS polygon column (the app only draws it; no spatial
  queries on it yet).
- The iOS app calls Nominatim, not the backend (keeps backend offline-testable).
- Kind is not editable after creation.
- Removed members can rejoin.
- **Editing location:** city/neighborhood edit = re-search a place (new outline, new center, new derived
  radius, all sent together). Interest edit = move the pin/radius; the PATCH sends `boundary: null`
  explicitly only when switching away from an outline. Omitted fields stay unchanged. An outline-less
  (pin fallback) city/neighborhood can be fixed by re-searching.
- **`radius_m` for city/neighborhood** is computed by the iOS app from the outline's extent and sent in the
  body; the backend only bounds-checks it (existing `0 < r ≤ 100 km`). Mock path derives it from the
  MapKit place region.
- **Seeded communities** (`slug` set): no location edit and no delete (protects the shared demo DB);
  name/description edit and member management stay allowed for their admins.
- **Last admin:** an admin cannot leave, demote themselves or be removed while they are the only admin,
  even if they are the only member; the way out is "Delete community". Self-demotion otherwise follows the
  same rule as demoting others.
- **Delete / edit side effects:** no extra warning beyond a confirmation naming the community and its member
  count; moving the location or shrinking the radius does not touch existing events or members.
- **Identity/privacy:** the members list returns display name and role only, no email. Callers are
  identified by the existing JWT auth; in the mock path the user is admin of communities they create.
- **Nominatim:** public endpoint, light use (one request per place pick), generic User-Agent
  `CommonGround-HackaTUM` with no personal contact details; a proxy or self-hosting is out of scope.
- **As built:** place search uses Nominatim directly (one request per search on submit, not Apple's search),
  so results and outlines come from one source; the mock path uses it too. Some places (e.g. "Schwabing") are
  only points in OpenStreetMap and fall back to a pin; district relations like "Schwabing-West" have outlines.
- **Update:** city/neighborhood communities must have a real outline; there is no pin fallback. Point-only
  names (e.g. "Giesing") are resolved by looking up the enclosing district (a second Nominatim request,
  "Covers Giesing · Untergiesing-Harlaching"). Results are limited to OSM `boundary`/`place` areas.
