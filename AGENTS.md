# AGENTS.md

Entry point for coding agents (Claude Code reads it through `CLAUDE.md`). Read this, then
`docs/agents/index.md`. Everything else is linked from there.

## The app in one paragraph
Common Grounds: a neighbourhood app against loneliness with a charity angle (HackaTUM 2026). People join
communities near them, meet at events, post what they or a charity **need** and what they **offer**,
chat, and post finished events with their impact to a newsfeed. SwiftUI iOS app → FastAPI backend →
Postgres/PostGIS, deployed on Google Cloud (Cloud Run + Cloud SQL).

## Commands
| What | Command |
|---|---|
| Local stack (db, migrations, backend with dev login) | `docker compose up -d --build` |
| Load demo data (idempotent) | `docker compose exec -T db psql -U app -q -1 -v ON_ERROR_STOP=1 < db/seed/dev.sql` |
| Fresh local DB (drops local data) | `scripts/dev-reset.sh` |
| **All checks (run before calling a change done)** | `scripts/check.sh` (`--skip-ios` without Xcode) |
| Backend tests only | `cd backend && uv run pytest` |
| End-to-end smoke test (API) | `uv run --project backend python scripts/smoke.py` |
| App in the simulator, logged in | build, then `xcrun simctl launch booted com.szuminska.commonground -devLogin <name>` |
| Deploy to GCP | merge to `main`: GitHub Actions tests, then runs `scripts/deploy.sh` (migrates, then deploys) |

## Rules
- **Schema changes:** a new Flyway file `db/migrations/V<n+1>__<name>.sql`, never edit an applied one.
  Update the hand-written SQLAlchemy models to match (`test_orm_models_match_database_columns` fails
  otherwise), `db/seed/dev.sql` and `backend/tests/test_seed.py`.
- **API changes:** update the Pydantic schema, a test under `backend/tests/`, `scripts/smoke.py` when it
  is part of the main flow, the iOS wire types in `ios/CommonGrounds/Core/Models.swift`, and
  `docs/agents/api.md`.
- **iOS:** views only talk to `Store` (`ios/CommonGrounds/Mock/Store.swift`); backend calls and mapping
  live in `Core/Backend.swift`. Keep the mock path (email preview) working. A new Swift file must be
  added to `ios/CommonGrounds.xcodeproj` (`cd ios && xcodegen generate`, `project.yml` is the source).
- Never set `DEV_LOGIN=1` in the cloud. The cloud DB holds the demo seed on purpose (team decision for the
  hackathon demo); re-running it there is harmless (idempotent), but ask before writing anything else to it.
- Keys and certificates (APNs `.p8`, etc.) live only in the git-ignored `secrets/` folder locally and in
  Secret Manager in the cloud. Never print them, never commit them.
- Commit or push only when asked.

## Keep this harness up to date
This file and `docs/agents/` are the shared memory between agent sessions. **Every agent that makes an
important change extends them in the same change:** a new product or architecture decision goes into
`docs/agents/decisions.md` (dated, with the reason), a new or changed endpoint into `docs/agents/api.md`,
a new place where things live or a new workflow into `docs/agents/index.md`, a new check into
`scripts/check.sh`. Keep entries short and current: delete what is no longer true instead of adding
"update:" notes.
