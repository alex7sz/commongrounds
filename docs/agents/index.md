# Agent index: where things are and how they fit

Start at `AGENTS.md` (commands, rules). Then: `decisions.md` (why things are the way they are),
`api.md` (endpoints and data model). Older design notes: `docs/superpowers/` (history, partly outdated:
skills/resources and the `news` table were replaced in V4).

## Architecture
```
iOS app (SwiftUI)                FastAPI backend (one service)          Postgres 16 + PostGIS
Views ──> Store ──> APIClient ──HTTPS/JSON──> routers ──raw SQL──> tables (Flyway migrations)
          (mock data when not signed in)      own JWT (7 days) after Sign in with Apple
```
- Cloud: Cloud Run service `api` (europe-west1, project `hackatum-2026`), Cloud SQL `app-db`,
  Artifact Registry `backend`, Cloud Run Job `migrate`, secrets `DATABASE_URL`, `JWT_SECRET`, optional `APNS_KEY`/`APNS_KEY_ID`/`APNS_TEAM_ID` (push),
  `DB_PASSWORD` in Secret Manager. URL: https://api-267959416894.europe-west1.run.app
- Deploys: `.github/workflows/deploy.yml` runs the tests + smoke test on every PR and push, and
  `scripts/deploy.sh` on every push to `main` (service account `github-deploy`, Workload Identity pool
  `github`, trusted only for `alex7sz/commongrounds` on `refs/heads/main`). A manual run from a laptop
  still works for the project owner.
- Photos: Cloud Storage bucket `hackatum-2026-photos` (public read by URL, no listing); service env
  `PHOTO_STORAGE=gcs`, `PHOTO_BUCKET=hackatum-2026-photos`.
- Local: `docker-compose.yml` runs db + flyway + backend on :8000 with `DEV_LOGIN=1`.

## Where things live
| Area | Path |
|---|---|
| Migrations (schema source of truth) | `db/migrations/V*.sql` |
| Demo data (dev only, mirrors the app's mock data) | `db/seed/dev.sql` |
| Migration image for the cloud job | `db/Dockerfile`, `db/migrate.sh` |
| Backend entry, router list | `backend/app/main.py` |
| Config (env vars), auth (Apple check, JWT, `current_user`) | `backend/app/core/` |
| Feature modules (`router.py` SQL, `schemas.py` Pydantic, `models.py` ORM) | `backend/app/modules/<name>/` |
| Posts: events, needs, offers, newsfeed posting, reactions | `modules/events/` (`select_events` builds every post response) |
| Newsfeed (`GET /news`) | `modules/news/router.py` |
| Chats, messages, unread | `modules/chat/` |
| Impact metrics | `modules/impact/` |
| Backend tests (real DB, each test rolled back) | `backend/tests/` (`helpers.py` builders) |
| Harness scripts | `scripts/check.sh`, `scripts/smoke.py`, `scripts/dev-reset.sh`, `scripts/deploy.sh` |
| iOS views | `ios/CommonGrounds/Features/<Tab>/` |
| Community page (opened everywhere via `.opensCommunity(id)`) | `Features/Communities/CommunityDetailView.swift`, `OpensCommunity.swift` |
| iOS state + actions used by every view | `ios/CommonGrounds/Mock/Store.swift` |
| iOS live mode: loading, mapping, polling | `ios/CommonGrounds/Core/Backend.swift` |
| iOS wire types (API JSON) | `ios/CommonGrounds/Core/Models.swift` |
| iOS UI domain types | `ios/CommonGrounds/Domain/DomainModels.swift` |
| iOS auth (Keychain token, Apple and dev login) | `ios/CommonGrounds/Core/AuthStore.swift` |
| Backend URL for the app | `ios/Config/Base.xcconfig` (`Local.xcconfig` overrides, git-ignored) |
| Mock data, hard-coded outlines, bundled photos | `ios/CommonGrounds/Mock/`, `Assets.xcassets` |
| Photo storage (local folder or GCS bucket), uploads | `backend/app/core/storage.py`, `modules/photos/`; iOS `Core/Backend.swift` (`uploadJPEG`, `uploadPhotos`) |

## How the app maps to the backend
The views were built against mock types; `Store` keeps those types and fills them from the API.
| UI (tab, type) | Backend |
|---|---|
| Feed: `Event` with `posted` | `GET /news`, posted events (`posted_at` set) |
| Events: `Event` | posts with `kind=event`; `GET /events` (all my communities) |
| Help: `SkillRequest` | posts with `kind=need` (tab will be replaced by a "needs" tab) |
| Share: `ResourceItem` | posts with `kind=offer`, capacity 1, claim = join |
| Chats: `Chat` | `GET /chats` + messages polled every 3 s while a chat is open |
| Community picker / finder: `Community` | `/me/communities` + `/communities/nearby` |
- Ids: UUID strings, except communities with a `slug` (seeded ones): the app uses the slug as id so the
  outlines in `Mock/*Boundaries.swift` match. `Store.serverCommunityID` maps back.
- Enum values (event type, need/offer category, reactions, community kind) are the Swift case names,
  e.g. `cleanup`, `care`, `bikes`, `party`, `neighborhood`.
- The whole Store reloads every 15 s and after each action (small data, simple and good enough).
- Search origin is `AppConfig.defaultLocation` (Munich); new communities/events are placed there or at
  the community center (the forms have no map pin yet).

## Workflows
- Change the schema: see the rules in `AGENTS.md`, then `docker compose run --rm flyway` locally,
  `scripts/check.sh`. The cloud gets it when the change is merged to `main` (CI runs `scripts/deploy.sh`).
- Try the app as a user: `docker compose up -d --build`, load the seed, join communities (in the app
  or `POST /communities/{id}/join`), launch the simulator build with `-devLogin <name>`.
- Screenshot the simulator: `xcrun simctl io booted screenshot out.png`.

## Known gaps (as of 2026-11-28)
- Photos: no profile photos on the backend yet (on the phone only); no deleting/reordering photos in the app
  (the API has DELETE); editing an offer in live mode is not supported.
- No device location yet; no map pin when creating things.
- Needs/offers: participants are accepted immediately (the `pending` status exists but is unused).
- No push notifications, no WebSockets (polling), no moderation, no account deletion endpoint.
- Email accounts, email verification, password reset, and charity review endpoints are live; a dedicated admin UI and
  production SMTP provider configuration remain deployment tasks.
