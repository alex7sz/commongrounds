# Community location picker and management Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox syntax.

**Goal:** Pick a community's location on a map when creating it, and let admins edit it, manage members and delete it.

**Architecture:** One migration adds `communities.boundary` (jsonb GeoJSON). New admin endpoints in the existing communities router. iOS: `PlaceSearch` (MapKit search + Nominatim outline), a shared `LocationPickerMap`, `CreateCommunityView` reused for edit, and a `MembersView`.

**Tech Stack:** FastAPI, SQLAlchemy + raw PostGIS SQL, Flyway, SwiftUI + MapKit, xcodegen.

**Spec:** `docs/superpowers/specs/2026-11-28-community-management-design.md`

## Global Constraints
- New Flyway file `db/migrations/V5__community_boundary.sql`; models, `db/seed/dev.sql`, `backend/tests/test_seed.py` kept in sync.
- API changes update the schema, tests, `scripts/smoke.py`, `Core/Models.swift`, `docs/agents/api.md`, `docs/agents/decisions.md`.
- iOS views talk only to `Store`; mock (email preview) path keeps working; new Swift files via `cd ios && xcodegen generate`.
- Seeded communities (`slug` set): no location edit, no delete. Last admin cannot leave, demote themselves or be removed.
- Do not commit or push; do not write to the cloud DB.

## Review Focus
- Non-admin calling any admin endpoint gets 403 (tested per endpoint).
- Demoting/removing/leaving as the only admin gives 409, even as sole member.
- Malformed or oversized `boundary` gives 422.
- Outline lookup failure falls back to a pin (iOS: Create stays enabled).
- Delete cascades memberships, chat, posts.

### Task 1: Backend (migration, endpoints, tests)
**Files:** create `db/migrations/V5__community_boundary.sql`; modify `communities/{models,schemas,router}.py`, `backend/tests/test_communities.py` (new tests in `backend/tests/test_community_admin.py`), `db/seed/dev.sql` (none needed), `scripts/smoke.py`, `docs/agents/api.md`, `docs/agents/decisions.md`.
**Produces:** `boundary` on community responses; `PATCH/DELETE /communities/{id}`; `GET /communities/{id}/members`; `PATCH/DELETE /communities/{id}/members/{user_id}`.
- [ ] Write failing tests (`test_community_admin.py`) for each endpoint, 403/409/422 cases, cascade delete, seeded guard.
- [ ] Run, see them fail. Implement migration, model, schemas, router. Run `docker compose up -d --build` then `cd backend && uv run pytest`.
- [ ] Extend smoke test and docs.

### Task 2: iOS wire types and Store
**Files:** modify `Core/Models.swift`, `Core/Backend.swift`, `Mock/Store.swift`, `Domain/DomainModels.swift`.
**Produces:** `Community.boundary: [CLLocationCoordinate2D]?`, `Community.isAdmin`, `Store.createCommunity(...location...)`, `Store.updateCommunity`, `Store.deleteCommunity`, `Store.members(of:)`, `Store.setRole`, `Store.removeMember`.
- [ ] Implement; build with xcodebuild.

### Task 3: Place search and picker UI
**Files:** create `Features/Communities/PlaceSearch.swift`, `Features/Communities/LocationPickerMap.swift`; modify `CreateCommunityView.swift`.
- [ ] Interest: centre-pin map + radius circle. City/neighborhood: search field, results, outline drawn, pin fallback.
- [ ] Build; run in simulator.

### Task 4: Admin screens
**Files:** create `Features/Communities/MembersView.swift`; modify `ProfileView.swift` (admin Edit/Members row), `CommunityFinderView.swift` (draw stored boundary).
- [ ] Implement with confirmations; build and check in the simulator.
