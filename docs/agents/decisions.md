# Decisions

Newest first. Each entry: what was decided, by whom (team = product owner's call, agent = agent's call
that the team can override), and why. When a decision is reversed, edit or delete its entry.

## 2026-11-29: email confirmation only when SMTP is configured
Signup (neighbors and charities) sends a confirmation email only when `SMTP_HOST` is set and `REQUIRE_EMAIL_VERIFICATION=1` (off by default: the app has no screen for the token, so users would be locked out after logging out); otherwise accounts work right away
(and a charity's contact email counts as confirmed), so a missing mail server cannot block registration. The hackathon VM cannot
send mail (outbound port 25 is blocked), so use an SMTP service on port 587 (e.g. Gmail app password, Brevo) via `SMTP_*` and `EMAIL_FROM`.
Password reset needs `SMTP_*` either way. The "Preview the app without an account" button is removed from the login sheet;
the mock session stays reachable only via the `mockSession` launch flag for UI tests.
With confirmation on, register returns `verification_required` instead of a session and the app shows "Check your inbox"; the first login needs the confirmed email. The email contains a link to `GET /auth/email/confirm` (a page with a Confirm button), so the app needs no token screen; `PUBLIC_BASE_URL` is the API's public URL.
Mail in the cloud: the hackathon team has no direct GCP access, so the deploy workflow passes the GitHub repository secrets
`SMTP_HOST`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `EMAIL_FROM` to Cloud Run as environment variables (`scripts/deploy.sh`). This
deviates from "keys live in Secret Manager": the SMTP password is readable by anyone with Cloud Run access. Move it to Secret Manager
(`--update-secrets SMTP_PASSWORD=...`) once someone with GCP access can.

## 2026-11-29: events that have passed
Team: a planned event whose time has passed is only shown to the people who took part (organizer and members).
Members get "Add photos" in the place of "Join" on its page, so the photos are there when the event is posted.
Agent: the rule is client-side (`Event.isPastDue` / `isVisible(to:)`); `GET /events` still returns such events.

## 2026-11-28: deploy from GitHub Actions
Team: every push to `main` deploys (tests + smoke test first), so teammates don't need GCP access and `main`
is always what runs. Agent: GitHub logs in through Workload Identity Federation (no key file) as
`github-deploy`, which can only push images and deploy Cloud Run (`artifactregistry.writer`, `run.developer`,
`serviceAccountUser` on the runtime account): no secrets, IAM, billing or direct DB access. The provider only
accepts tokens for this repo's `main`; renaming or moving the repo means updating its attribute condition.

## 2026-11-28: photo uploads
Team: photos are served from a **public-read Cloud Storage bucket with random keys** (option A): stable URLs
the app can cache, no URL signing. Anyone with a photo's link can see it; links only reach members through the
API. Switch to a private bucket with signed URLs (option B) before a real launch: only the URL building in
`app/core/storage.py` changes. Offers can have several photos (carousel), like events. Profile photos: see 2026-11-29 below.

Agent:
- Uploads go through the backend (`POST /events/{id}/photos`, multipart), not straight to the bucket: one
  place for permissions and the DB row. Events/needs: accepted participants upload; offers: only the owner.
  Uploader or organizer deletes. Max 5 MB, JPEG/PNG/HEIC by magic bytes, 20 photos per post.
- The app shrinks to max 1600 px and re-encodes to JPEG before uploading, which also drops GPS metadata.
- The bucket grants `allUsers` `storage.legacyObjectReader` (objects.get only), so it cannot be listed.
- Local development stores files in the compose `media` volume, served at `/media` (`PHOTO_STORAGE=local`).
- Seeded demo events without uploads still show the bundled photos of their type; real posts show only uploads.

## 2026-11-28: email and charity accounts
Team: email/password accounts are independent from Apple accounts; users do not link the two login methods.
Charities use the same app and login sheet, with a separate charity signup option. Charity profiles require an
official website and external donation URL, start as `pending`, and receive the verified badge only after review.
For local testing only, the `CHARITY_DEMO_CODE` works when `DEV_LOGIN=1`; it must never be configured in cloud.

Charities need no admin. The badge (shown as "Verified website", never as an endorsement) is granted automatically only when ALL hold: the contact email is confirmed and is on the charity's website domain (free-mail never counts), and the website serves the charity's `proof_token` at `/.well-known/common-ground.txt` (`POST /me/charity/check-website`; HTTPS, public IPs only, no redirects). Registration rejects donation links off the website's domain unless on a known platform (PayPal, Betterplace, GoFundMe...), duplicate or look-alike names/hosts (V10 unique indexes + `charity_trust.looks_like`). Three distinct user reports (`POST /charities/{id}/report`) set the status to `suspended`, which hides the badge. Sensitive endpoints are rate limited per IP (in memory, single process). The `X-Admin-Token` endpoints stay as an optional manual override. Not built: registry lookup, domain-age check, a report button in the UI (charities are not shown to other users yet), a waiting period for new charities (they cannot post yet).
The first directory scope is Munich, with a data model that can expand across Germany. External website scraping or
arbitrary API imports are deferred in favor of curated profiles and external links.

Agent: passwords use the standard-library scrypt KDF with a per-password random salt and encoded parameters.
Verification and password-reset tokens are stored only as SHA-256 hashes, expire, and are single-use. Email delivery
uses generic SMTP configuration (`SMTP_*`, `EMAIL_FROM`); local `DEV_LOGIN=1` may expose reset tokens for testing,
but production responses never expose them.

## 2026-11-28: chat origin navigation
Agent: chats show a compact tappable origin card that opens the originating event, wanted request, offer, or community detail view; direct chats have no origin card. `Chat` carries the origin ID from existing API metadata so navigation does not depend on matching titles. The chat list can be filtered by conversation type alongside search, and swipe-delete hides a chat locally without deleting shared history for other members.

## 2026-11-28: demo data in the cloud
Team: the cloud database was loaded with `db/seed/dev.sql` so the hackathon demo is not empty. Real users
join the seeded communities like any other. Remove the seed rows (ids starting `5eed0000-`) before a real launch.

Agent: a login that brings an Apple name fills in a missing user name (Apple sends it only on the first
authorization); an existing name is never overwritten.

## 2026-11-28: end-to-end connection (V4)
Team:
1. **Newsfeed = posted events.** An event that took place can (not must) be posted by its organizer with a
   caption, a story and its impact; it then appears in the feed. The separate `news` table was dropped.
2. **Impact = categorical metrics with an amount**: bags of litter collected (`litter-bags`), km run
   (`km-run`), donations (`donations`, any kind: money, food, things). A community's impact is the sum over
   its posted events. Community impact tags were dropped.
3. **Events have a free-text place** (`events.place`) next to the optional map point.
4. **Chats:** every post has a group chat for its accepted participants, every community has one for its
   members, and users can open a private chat with an event's organizer. Direct chats are generic
   user-to-user chats so they can later be opened from anywhere.
5. **Help and Share tabs will be replaced** by a "needs" tab (a person or charity is searching for
   something, e.g. food donations for a food bank) and an "offers" tab (members give things away), both
   with the charity idea. Post kinds are therefore `event | need | offer` (skill/resource + direction
   were dropped). Until the new tabs exist, Help shows needs and Share shows offers.
6. **Communities have a kind** (city / neighborhood / interest). OpenStreetMap areas come later; outlines
   stay hard-coded in the app, linked by `communities.slug`.
7. **Reactions are stored** per event and user; only 🎉 ❤️ 🤩 (`party`, `heart`, `wow`).
8. **Chat uses a WebSocket while open**, with HTTP history/message endpoints retained for durable writes and reconnect recovery. Typing indicators are ephemeral and never persisted.

Agent:
- Chat notification preferences are local to the phone, while APNs device tokens are registered per user/device on the backend.
- **Chat pushes (2026-11-28):** `POST /chats/{id}/messages` sends an APNs alert to the other members' devices as a background task (`notifications/apns.py`, token auth with a .p8 key over HTTP/2). Opt-in by config: without `APNS_KEY`, `APNS_KEY_ID`, `APNS_TEAM_ID` nothing is sent (local, tests, cloud until the key is set). `APNS_SANDBOX=1` for builds run from Xcode, unset for TestFlight/App Store (Xcode rewrites `aps-environment` to production when signing for distribution). A token belongs to one user: registering it removes it from others. Dead tokens (410 / BadDeviceToken) are deleted. Not yet done: tapping a push does not open the chat.
- Statuses depend on the kind: events `planned → took_place | cancelled`, needs/offers
  `open → done | cancelled`. A posted event cannot change its status. The DB enforces both.
- `capacity` counts accepted participants without the organizer; joining a full post gives 409. Offers
  created in the app have capacity 1, so "claim" = join.
- Joining is accepted right away for every kind (the `pending` participant status stays unused for now).
- Reactions and creating posts need community membership; reading a single post does not.
- `POST /auth/dev` (only with `DEV_LOGIN=1`, local compose) so tests, the smoke test, agents and the
  simulator (`-devLogin <name>`) can log in without an Apple ID.
- The app keeps the mock types and switches between mock data (email preview) and live data in `Store`,
  so the views barely changed. UI changes made: the post sheet asks for a metric + amount instead of
  free text, the event page has a "Message" button for the organizer, `ChatKind.community` was added.
- The free-text "when" of the Help form has no column; it is appended to the need's description.
- The dev seed mirrors the prototype's mock data (same community slugs, events, chats) so the demo looks
  the same on live data.

## 2026-11-28: community location and management
- New communities are placed on a map. Interest = pin + radius circle; city/neighborhood = place search whose
  OpenStreetMap outline (Nominatim, called from the iOS app) is stored in `communities.boundary` (jsonb); no
  outline found = pin fallback. The client computes `radius_m` from the outline; the backend only bounds-checks.
- The create form offers **Place** or **Other** (the `interest` kind; the app shows it as "Other", the API value stays `interest`). A place's type (City / Neighborhood) is detected from
  OpenStreetMap's `addresstype` (`PlaceSearch.kind(of:)`) and can be corrected on the selected-place card.
  Local matches (bundled Munich areas) update while typing; OpenStreetMap is searched only on tap/return
  (the public service forbids autocomplete).
- Admins (membership role `admin`) can edit, manage members and delete. A community always keeps one admin:
  the last admin can't leave, demote themselves or be removed (delete the community instead).
- Duplicates: `POST/PATCH /communities` answer 409 when a community of the same type has the same name within
  25 km, or (city/neighborhood) a center within 500 m. The app checks the same rules while you fill in the form
  and offers "Join" instead (`Store.similarCommunity`).
- Seeded communities (`slug` set) can't be deleted or moved (protects the shared demo DB).

## 2026-11-28: earlier
- Monorepo, modular FastAPI monolith, Flyway SQL migrations, hand-written SQLAlchemy models, PostGIS.
- **Call for people (2026-11-28):** an organizer can send a reminder when too few people joined. It lives on
  the event row (`reminder_at`, `reminder_message`), not in a news table, so the feed stays "derived from
  events". It is shown only while true (planned, not started, spots left) and can be sent once per 24 h. Only
  planned events can be edited, and capacity cannot drop below the joined count. No push for reminders yet.
- **Requests and offers join the newsfeed (2026-11-28):** a request or offer that is `done` can be posted like a
  finished event (caption, story, photos, edit afterwards), and an open request can call for helpers (same
  reminder as events). The iOS app maps them to `Store.exchangePosts` (live mode only), kept out of the Events tab.
  In live mode "Mark as fulfilled" / "Handed over" now set the status to `done`; posting is then done from the
  newsfeed's Post news button. Mock (email preview) mode does not post requests and offers yet.
- Sign in with Apple is the only real login; the backend issues its own HS256 JWT (7 days).
- No home location is stored for users (privacy); search uses the phone's location.
- "Anyone can join anything": distance only ranks recommendations.
- Hosting: GCP Cloud Run + Cloud SQL (db-f1-micro), secrets in Secret Manager, migrations as a Cloud Run
  Job before each deploy (`scripts/deploy.sh`).

- 2026-11-29 One community page: `CommunityDetailView` is the single destination for every community tap (profile
  cards, finder rows, community names on event/wanted/offered screens, chat origin card), opened with
  `.opensCommunity(id)`. The member list is visible to members only; non-members see just the count (privacy).

## 2026-11-29: profile photos
Team: people can set a profile photo. `users.photo_key` (V13) holds the object name in the same photo bucket
(`users/<user>/<uuid>.<ext>`, public read, random keys like post photos). `PUT /me/photo` replaces it (the old
object is deleted), `DELETE /me/photo` clears it. The API returns `photo_url` for me, post participants, community
members and chat members, and `user_photo_url` on messages. The app shows it in `AvatarView` and the profile page
(a photo picked on this phone still wins for the own avatar); without a photo it keeps the initials. The old
sketch avatars stay only as the mock-mode demo pictures.
