# Event management Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Better create-event flow, editing planned events, a "done & post" prompt, and an organizer "call for people" reminder that shows as a card in the community newsfeed.

**Architecture:** Two nullable columns on `events` hold the reminder; the backend gains `PATCH /events/{id}`, `POST`/`DELETE /events/{id}/reminder`, and `/news` returns recaps plus active reminders. The iOS app derives its feed client-side from `/events` (it never calls `/news`), so it mirrors the "active reminder" rule in one computed property on `Event`.

**Tech Stack:** FastAPI + SQLAlchemy raw SQL + Flyway + pytest (backend); SwiftUI + `Store` + xcodegen (iOS); MapKit `MKLocalSearchCompleter` for meeting-point suggestions.

**Spec:** `docs/superpowers/specs/2026-11-28-event-management-design.md`

## Global Constraints
- New Flyway file `db/migrations/V11__event_reminder.sql`; never edit applied migrations.
- Reminder message max **280** chars; cooldown **24 h** between reminders per event.
- Edit and reminder apply to `kind = 'event'` and `status = 'planned'` only; organizer only (403).
- Capacity counts accepted `participant` rows, organizer not counted (same rule as `join_event`).
- Views talk only to `Store`; backend calls and mapping live in `Core/Backend.swift`; keep the mock (email preview) path working.
- New Swift files: run `cd ios && xcodegen generate`.
- API changes also update `backend/tests/`, `scripts/smoke.py`, `ios/CommonGrounds/Core/Models.swift`, `docs/agents/api.md`; add a dated entry to `docs/agents/decisions.md`.
- Commit or push only if the user asks (project rule), so there are no commit steps; leave changes in the working tree.
- Run `scripts/check.sh` (`--skip-ios` without Xcode) before calling anything done.

## Review Focus
- Event in the past or with `starts_at` null gets a reminder request: past is 409, null is allowed.
- Capacity set to exactly the current joined count (full): reminder is not active, "Call for people" hidden.
- Organizer lowers capacity below joined count: 422, nothing changes.
- Member of another community calls `/news` or tries to edit/remind: sees no card / gets 403.
- Event gets cancelled or marked `took_place` while a reminder is set: card disappears, no stale card.
- Photos added after the event took place and after it was posted: allowed for people who joined, refused for others, capped at the existing per-post maximum.

---

### Task 1: Migration, model, seed
**Files:**
- Create: `db/migrations/V11__event_reminder.sql`
- Modify: `backend/app/modules/events/models.py`, `db/seed/dev.sql`, `backend/tests/test_seed.py`
- Test: `backend/tests/test_models.py` (existing `test_orm_models_match_database_columns` must pass)

**Interfaces:**
- Produces: columns `events.reminder_at timestamptz NULL`, `events.reminder_message text NULL`; ORM attributes `Event.reminder_at`, `Event.reminder_message`.

- [ ] **Step 1:** Run `cd backend && uv run pytest tests/test_models.py -q`; note it passes (baseline).
- [ ] **Step 2:** Write `V11__event_reminder.sql`: add both columns; `CHECK (reminder_message IS NULL OR char_length(reminder_message) <= 280)`; `CHECK (reminder_at IS NULL OR kind = 'event')`.
- [ ] **Step 3:** Add the two `Mapped` columns to `Event` in `models.py`. Run the models test: PASS.
- [ ] **Step 4:** In `db/seed/dev.sql` add an idempotent `UPDATE events SET reminder_at = now() - interval '2 hours', reminder_message = 'We still need a few more hands!'` on one seeded planned event that has a capacity with spots left and a future start (set a capacity on it in the seed if none has one). Add a `test_seed.py` assertion: exactly one seeded event has `reminder_at IS NOT NULL`.
- [ ] **Step 5:** Run `uv run pytest tests/test_seed.py tests/test_models.py tests/test_schema.py -q`: PASS.

### Task 2: Backend, edit an event
**Files:**
- Modify: `backend/app/modules/events/schemas.py`, `backend/app/modules/events/router.py`
- Test: `backend/tests/test_events.py`

**Interfaces:**
- Produces: `class EventUpdate(BaseModel)` with optional `name, description, starts_at, place, lat, lon, type, capacity` (same field limits as `EventCreate`; lat/lon together; `model_fields_set` decides what is updated, so explicit `null` clears `description/place/capacity/starts_at`); route `PATCH /events/{event_id}` → `EventOut`.

- [ ] **Step 1:** Write failing tests (use existing `_create_event`, `_join_community`, `auth`, `other`, `community` fixtures): `test_organizer_can_edit_planned_event` (name+place+capacity change, response reflects them), `test_edit_requires_organizer` (member who is not organizer → 403), `test_edit_rejects_capacity_below_joined` (2 joined, capacity 1 → 422, event unchanged), `test_edit_rejects_non_planned_event` (after `took_place` → 409), `test_edit_rejects_need_and_offer` (→ 409), `test_edit_updates_location_together` (lat only → 422).
- [ ] **Step 2:** Run them: FAIL (405/404).
- [ ] **Step 3:** Implement `update_event(event_id, body: EventUpdate, user, session) -> dict` in `router.py`. Build the `UPDATE` from `body.model_fields_set` only; location uses the same `ST_SetSRID(ST_MakePoint(...))` expression as `create_event`; capacity check counts `participants` with role `participant` and status `accepted`.
- [ ] **Step 4:** Run `uv run pytest tests/test_events.py -q`: PASS.
- [ ] **Step 5:** In `backend/tests/test_photos.py` add `test_participant_can_upload_after_event_took_place_and_after_posting` (organizer and a joined participant both get 201 in each state) and `test_non_participant_cannot_upload_after_posting` (403). The upload endpoint already allows this; the tests pin it so the iOS "add photos later" feature can rely on it. Run `uv run pytest tests/test_photos.py -q`: PASS.

### Task 3: Backend, reminder and news feed
**Files:**
- Modify: `backend/app/modules/events/schemas.py`, `backend/app/modules/events/router.py`, `backend/app/modules/news/router.py`
- Test: `backend/tests/test_events.py`, `backend/tests/test_posts.py` (wherever `/news` tests live; grep `"/news"`)

**Interfaces:**
- Consumes: Task 1 columns.
- Produces: `class ReminderIn(BaseModel)` with `message: str | None = Field(default=None, max_length=280)`; `EventOut` gains `reminder_at: datetime | None`, `reminder_message: str | None`, `spots_left: int | None` (computed in `_COLUMNS`: `capacity - count(accepted participants with role 'participant')`, NULL when unlimited); routes `POST /events/{event_id}/reminder` → `EventOut`, `DELETE /events/{event_id}/reminder` → 204; `GET /news` returns posted events plus active reminders.
- Active reminder (SQL, shared by `/news`): `e.reminder_at IS NOT NULL AND e.kind = 'event' AND e.status = 'planned' AND (e.starts_at IS NULL OR e.starts_at > now()) AND (e.capacity IS NULL OR spots_left > 0)`.

- [ ] **Step 1:** Write failing tests: `test_reminder_sets_fields_and_spots_left`, `test_reminder_requires_organizer` (403), `test_reminder_rejects_full_event` (409), `test_reminder_rejects_past_event` (409), `test_reminder_rejects_cancelled_event` (409), `test_reminder_cooldown` (second call within 24 h → 409; after setting `reminder_at` to 25 h ago via SQL → 200), `test_delete_reminder_clears_it` (204, `reminder_at` null), `test_news_includes_active_reminder_for_community_member`, `test_news_hides_reminder_when_full_started_cancelled_or_done`, `test_news_excludes_other_communities`, `test_news_orders_by_post_or_reminder_time` (a recap posted earlier than a reminder comes after it).
- [ ] **Step 2:** Run: FAIL.
- [ ] **Step 3:** Add the fields to `EventOut` and `_COLUMNS`; implement `send_reminder(event_id, body: ReminderIn, user, session)` and `clear_reminder(...)`; the cooldown compares `now() - reminder_at < interval '24 hours'`.
- [ ] **Step 4:** Change `newsfeed()` in `news/router.py` to pass a `where` of `(posted_at IS NOT NULL OR <active reminder>)` AND membership, with `order="coalesce(e.posted_at, e.reminder_at) DESC, e.id"`. A posted event never counts as an active reminder (status is `took_place` by then).
- [ ] **Step 5:** Run `uv run pytest -q`: PASS.

### Task 4: Backend docs and smoke test
**Files:**
- Modify: `scripts/smoke.py`, `docs/agents/api.md`, `docs/agents/decisions.md`

- [ ] **Step 1:** Extend `scripts/smoke.py` main flow: create event with capacity, edit its name, send reminder, assert it appears in `/news` for a second community member, cancel the event, assert it is gone.
- [ ] **Step 2:** Add rows to `docs/agents/api.md` for `PATCH /events/{id}`, `POST`/`DELETE /events/{id}/reminder`, and update the `GET /news` row. Add a dated `decisions.md` entry: reminder lives on the event row (not a news table), why, and the 24 h cooldown.
- [ ] **Step 3:** Run `docker compose up -d --build` then `uv run --project backend python scripts/smoke.py`: exits 0.

### Task 5: iOS data layer
**Files:**
- Modify: `ios/CommonGrounds/Core/Models.swift` (`APIPost`), `ios/CommonGrounds/Domain/DomainModels.swift` (`Event`), `ios/CommonGrounds/Core/Backend.swift` (`event(from:communityID:)`), `ios/CommonGrounds/Mock/Store.swift`

**Interfaces:**
- Produces: `APIPost` gets `reminderAt: Date?`, `reminderMessage: String?`, `spotsLeft: Int?`. `Event` gets `var capacity: Int? = nil`, `var reminderAt: Date? = nil`, `var reminderMessage = ""`, and `var hasActiveReminder: Bool` (reminderAt != nil, `status == .upcoming`, `date > Date()`, `capacity == nil || attendeeIDs.count - 1 < capacity!`, organizer excluded from the count).
- `Store`: `func updateEventDetails(_ id: String, title: String, type: EventType, date: Date, place: String, coordinate: CLLocationCoordinate2D?, capacity: Int?, details: String)`; `func sendReminder(_ id: String, message: String)`; `func clearReminder(_ id: String)`; `feedItems: [Event]` = `feedPosts` plus events with `hasActiveReminder` in active communities, newest of `postedAt ?? reminderAt` first; `createEvent` gains `coordinate: CLLocationCoordinate2D?` and `capacity: Int?` parameters (nil coordinate keeps today's community-centre fallback).
- Live mode calls `PATCH /events/{id}`, `POST`/`DELETE /events/{id}/reminder` through `perform(...)` like the neighbouring methods; mock mode mutates `events` via `updateEvent`.

- [ ] **Step 1:** Add the fields and mapping (`e.capacity = p.capacity; e.reminderAt = p.reminderAt; e.reminderMessage = p.reminderMessage ?? ""`). Build: `xcodebuild -project ios/CommonGrounds.xcodeproj -scheme CommonGrounds -destination 'generic/platform=iOS Simulator' build` succeeds.
- [ ] **Step 2:** Implement the `Store` methods and `hasActiveReminder`; update the one existing `createEvent` call site in `CreateEventView` to compile (full UI change is Task 6). Build succeeds.
- [ ] **Step 3:** Mock mode: seed one upcoming event with a capacity and `reminderAt` in `MockData` so the card is visible in the email-preview path.

### Task 6: iOS create/edit form
**Files:**
- Create: `ios/CommonGrounds/Features/Events/EventFormView.swift`, `ios/CommonGrounds/Features/Events/MeetingPointSearch.swift`
- Modify: `ios/CommonGrounds/Features/Events/EventsView.swift` (remove `CreateEventView`, update its call sites), then `cd ios && xcodegen generate`.

**Interfaces:**
- Produces: `struct EventFormView: View { init(editing: Event? = nil) }`, a paged form (type/title/description → date/time/place/capacity → community/photos → preview) used for both create and edit; Create calls `store.createEvent(...)`, edit calls `store.updateEventDetails(...)` (community picker hidden when editing). `final class MeetingPointSearch: NSObject, ObservableObject, MKLocalSearchCompleterDelegate` with `@Published var suggestions: [MKLocalSearchCompletion]` and `func resolve(_ c: MKLocalSearchCompletion) async -> (name: String, coordinate: CLLocationCoordinate2D)?` (spec said reuse `PlaceSearch`, but that returns community outlines from Nominatim; MapKit suits a street-level meeting point, so this is a deliberate deviation).
- Capacity field is optional (empty means unlimited); when editing, minimum is the current joined count.
- Preview step renders the real `EventCard` for the entered values.
- Photos (add when creating): selected images are kept in `@State` and uploaded after creation through the existing `uploadPhotos` path (needs the new event id, so `Store.createEvent` must return or publish the created id; use whatever the live branch already knows from the `APIPost` response).

- [ ] **Step 1:** Build `MeetingPointSearch` and `EventFormView` with the steps above; keep existing components (`CreateHero`, `CreateRow`, `FilterChip`, `DescriptionBox`, `CommunityPicker`, `createBottomBar`).
- [ ] **Step 2:** Point the existing "new event" navigation at `EventFormView()`; delete `CreateEventView`.
- [ ] **Step 3:** Build, launch in the simulator with `-devLogin`, create an event with a searched place, a capacity of 3 and a photo; verify it appears with the right pin. (Use the `run` skill.)

### Task 7: iOS detail actions and feed card
**Files:**
- Modify: `ios/CommonGrounds/Features/Events/EventsView.swift` (`EventDetailView.actions`), `ios/CommonGrounds/Features/Newsfeed/NewsfeedView.swift`
- Create: `ios/CommonGrounds/Features/Events/ReminderSheet.swift`, `ios/CommonGrounds/Features/Newsfeed/ReminderCard.swift`, then `xcodegen generate`.

**Interfaces:**
- Consumes: `Store.sendReminder`, `Store.clearReminder`, `Store.updateEventDetails`, `Store.feedItems`, `Event.hasActiveReminder`.
- Produces: `struct ReminderSheet: View { let event: Event }` (optional message, 280 limit with counter, "Send to community"); `struct ReminderCard: View { let eventID: String; let onOpen: () -> Void }` showing "Needs N more people", date, place, the message, and a Join button that calls the existing join action.

- [ ] **Step 0 (photos after the event):** today `photoRow(_:canAdd:)` with `AddPhotosButton` only appears in `newsDetail` (posted events). Show the same `photoRow(e, canAdd: going)` in `eventDetail` too, so anyone who joined (organizer included) can add photos while the event is planned, after it took place and before it is posted. `PostEventSheet` shows a hint "Add photos first, they appear in the feed" when the event has none. Photos stay addable after posting (existing `newsDetail` behaviour). Verify in the simulator: add a photo to a planned event, to a completed unposted event, and to a posted one.
- [ ] **Step 1:** In `actions(_:)` for an organizer on an `.upcoming` event: add "Edit event" (opens `EventFormView(editing:)`), "Call for people" (opens `ReminderSheet`; hidden when full or in the past; if a reminder is active show "Remove reminder" instead), and when `e.date < Date()` a top banner "Did it happen? Mark as done & post" that calls `store.markCompleted(e.id)` then presents `PostEventSheet`.
- [ ] **Step 2:** `NewsfeedView` iterates `store.feedItems`; items with `posted == false` render `ReminderCard`, others `PostCard`. Update the empty-state copy to mention reminders.
- [ ] **Step 3:** Build and, in the simulator with two dev logins in one community, send a reminder as the organizer, see the card as the other user, join from the card (card disappears when full), and verify an edited event shows the new values.

### Task 8: Final verification
- [ ] **Step 1:** `scripts/check.sh` exits 0 (all backend tests, smoke, iOS build).
- [ ] **Step 2:** Re-run the Review Focus scenarios manually or via tests; confirm each is covered by a test from Tasks 2-3.
- [ ] **Step 3:** Report to the user what changed and that nothing is committed.
