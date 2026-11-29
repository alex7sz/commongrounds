# Event management: better create, edit, post-when-done, "needs people" reminder

Date: 2026-11-28. Branch: `worktree-event-management`. Status: awaiting approval.

## Intent and why
Organizers should be able to plan an event properly, fix it after planning, close the loop by posting it to
the newsfeed once it happened, and call for more people when too few have joined. The app fights loneliness,
so an event that stays empty is the failure we want to prevent: the reminder reaches the whole community, not
only people who already joined.

## Goals
1. A better "add event" flow (stepped, with map place search, capacity, photos, a preview).
2. The organizer can edit a planned event.
3. When an event is over, the organizer is prompted to "Mark as done & post"; posting puts a recap in the feed
   (this machinery exists: `PATCH /events/{id}/status` then `POST /events/{id}/post`).
4. The organizer can send a "needs people" reminder; every community member sees it as a card in the newsfeed.
5. Photos can be added when creating an event and later (planned, after it took place, after it was posted) by
   everyone who joined, organizer included. The backend already allows it at any status; the app only offered
   it on posted events, so the event detail page gets the add-photos row too.

## Non-goals / anti-goals
- No push notification for the reminder this round (chat pushes exist in `notifications/apns.py`; can follow).
- No separate `news_posts` table, no change to how recaps work. Recaps stay "posted events".
- Needs and offers are untouched. Editing and reminders apply to `kind = 'event'` only.
- Anti-goal: a reminder card that lingers after it stopped being true (full, started, cancelled).

## Approaches considered
- **A. Reminder as a feed item on the event row (chosen).** New nullable `events.reminder_at` and
  `events.reminder_message`. `/news` returns recaps plus events with an active reminder. Smallest change, keeps
  the decision "the feed is derived from events".
- B. Separate `news_posts` table for recaps and reminders. More flexible, but reverses the earlier decision to
  drop the `news` table and needs migrating existing posts. Not needed for the demo.
- C. Reminder as a community chat message plus push. Cheap, but not a news post.

## Design

### Database (`db/migrations/V11__event_reminder.sql`, never edit applied ones)
- `ALTER TABLE events ADD COLUMN reminder_at timestamptz, ADD COLUMN reminder_message text` (max 280 chars,
  check constraint). Reminder only valid for `kind = 'event'`: check `reminder_at IS NULL OR kind = 'event'`.
- Update the SQLAlchemy model in `events/models.py`, `db/seed/dev.sql` (one seeded planned event with a
  reminder) and `backend/tests/test_seed.py`.

### Backend (`backend/app/modules/events/`)
- **`PATCH /events/{id}`** (`EventUpdate`, all fields optional: name, description, starts_at, place, lat, lon,
  type, capacity). Organizer only (403), `kind = 'event'` and `status = 'planned'` only (409 otherwise).
  Capacity cannot drop below the accepted participant count (422). Same lat/lon-together rule as create.
  Reuses `select_events`.
- **`POST /events/{id}/reminder`** `{message?}`. Organizer only; event must be `planned`, not full, and
  `starts_at` null or in the future (409 otherwise). Rate limit: 409 if the last reminder is under 24 h old.
  Sets `reminder_at = now()` and the message. Returns `EventOut`.
- **`DELETE /events/{id}/reminder`** clears it (organizer only, 204).
- **`EventOut`** gains `reminder_at`, `reminder_message`, and a computed `spots_left` (capacity minus accepted
  participants, null when unlimited).
- **`GET /news`** returns posted events (as now) UNION events with an *active* reminder in the caller's
  communities. Active = `reminder_at IS NOT NULL AND status = 'planned' AND (starts_at IS NULL OR
  starts_at > now()) AND (capacity IS NULL OR spots left > 0)`. Ordered by `coalesce(posted_at, reminder_at)`
  descending. A posted event is never a reminder card. Clients tell the two apart by `posted_at` being null.
- Updating capacity so the event is no longer full makes an existing reminder active again; that is fine.
- Tests in `backend/tests/test_events.py` (edit rules, reminder rules, news ordering and expiry);
  `scripts/smoke.py` gets the create, edit, remind, news path; `docs/agents/api.md` and
  `docs/agents/decisions.md` (dated entry: reminder lives on the event row, why) are updated.

### iOS (`ios/CommonGrounds`)
- Wire types in `Core/Models.swift`, calls in `Core/Backend.swift`, state in `Mock/Store.swift` (views only talk
  to `Store`; keep the mock/email-preview path working, mock mirrors the new behaviour).
- **Create flow** (replaces `CreateEventView`, new file `Features/Events/EventFormView.swift` shared with edit):
  steps (1) type, title, description; (2) date and time, place using `PlaceSearch` (gives lat/lon), capacity;
  (3) photos (existing `AddPhotosButton` logic), community; then a preview card exactly as it will appear in
  the list, and "Create event".
- **Edit:** "Edit event" in the organizer actions of `EventDetailView` for planned events, opening the same form
  prefilled; saves via `PATCH`.
- **Done and post:** once `starts_at` has passed and the event is still `planned`, the organizer sees a banner
  "Did it happen? Mark as done & post" on the detail page; it sets `took_place` and opens `PostEventSheet`.
  The organizer can still cancel instead.
- **Reminder:** "Call for people" button on a planned, not-full event (organizer only) with an optional message
  sheet. In `NewsfeedView` a reminder card is distinct from recap cards: "Needs N more people", date, place,
  a Join button. Joining from the card uses the existing join call.
- New Swift files are added via `cd ios && xcodegen generate`.

## Constraints
- Run `scripts/check.sh` (`--skip-ios` without Xcode) before calling it done.
- Nothing is committed or pushed unless asked; the cloud DB is not touched (migration applied by `scripts/deploy.sh`).

## Left to the builder (my calls, shown so they can be checked)
- 24 h reminder cooldown and 280-char message limit.
- Card styling for the reminder in the feed and exact copy of the prompts.
- Whether the stepped create flow is a paged `TabView` or a scrolling form with sections.
- Photos in the create flow are uploaded after the event exists (the upload needs an event id).
