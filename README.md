# Community app

Neighbourhood anti-loneliness app: SwiftUI iOS client, FastAPI backend, Postgres/PostGIS.

## Prerequisites

- Docker (with Compose)
- [uv](https://docs.astral.sh/uv/) (Python tooling for the backend tests)
- Xcode, plus XcodeGen for the iOS project: `brew install xcodegen`

## Stack

```bash
cp .env.example .env
docker compose up -d --build   # db, flyway migrations, backend
curl localhost:8000/health
docker compose logs flyway     # a fresh database applies all migrations (currently 3)
docker compose exec db psql -U app -c '\dt'   # check tables
```

The backend is at http://localhost:8000. Stop with `docker compose down`.

If host port 5432 is already in use, set `DB_PORT` in `.env` (e.g. `DB_PORT=55432`). The host-side
database URL then uses that port, in the SQLAlchemy psycopg form:
`postgresql+psycopg://app:app@localhost:55432/app`.

## Tests

Postgres must be running (`docker compose up -d db flyway`). Nothing loads `.env` automatically
under pytest, so pass the URL when the port is not 5432:

```bash
cd backend
uv run pytest
# non-default port:
DATABASE_URL=postgresql+psycopg://app:app@localhost:<DB_PORT>/app uv run pytest
```

## Dev seed data

`db/seed/dev.sql` fills a development database with demo users, communities, posts, tags and news
so the app is not empty. It is for development only (never a migration, never run it in
production). It is idempotent: fixed UUIDs and `ON CONFLICT DO NOTHING`, and it never changes or
deletes existing rows. The seed users cannot log in.

```bash
docker compose exec -T db psql -U app -1 -v ON_ERROR_STOP=1 < db/seed/dev.sql
```

Run it from the repo root with the stack up.

## Configuration

- The compose DB credentials (`app` / `app` / `app`) are fixed dev values in `docker-compose.yml`.
- Compose reads `.env` for `DB_PORT`, `JWT_SECRET` and `APPLE_BUNDLE_ID`. Set a real `JWT_SECRET`.
- `APPLE_BUNDLE_ID` must equal the iOS bundle ID in Xcode (`ios/project.yml`), because Apple sets
  the identity token audience to it; otherwise sign-in returns 401.

## iOS

```bash
cd ios && xcodegen generate
```

### UI prototype (mock data)

The app currently runs the high-fidelity UI prototype on **mock data**. Only Sign in with Apple talks to
the backend; every other screen reads from `ios/CommunityApp/Mock/` (`Store.swift`, `MockData.swift`).
Connecting the screens to the API means replacing the `Store` methods there, the views stay as they are.

- Design tokens (colors for light/dark, Geist font): `ios/CommunityApp/Design/Theme.swift`
- Domain types the screens use: `ios/CommunityApp/Domain/DomainModels.swift`
- The email form on the login screen is UI only (marked `TODO(backend)`) and opens the app with mock data.
- Placeholder photos and map data (OpenStreetMap, ODbL): see `docs/photo-credits.md`.

Then open `ios/CommunityApp.xcodeproj` and:

- Set your Apple developer team (`DEVELOPMENT_TEAM`) and your bundle ID
  (`PRODUCT_BUNDLE_IDENTIFIER`) in `ios/project.yml`, and regenerate. The bundle ID must equal
  `APPLE_BUNDLE_ID`.
- Enable the Sign in with Apple capability for your team in Xcode.

### Running on a real iPhone

The app reads the backend address from `API_BASE_URL` (`ios/Config/Base.xcconfig`, default
`http://localhost:8000`, which only works in the simulator). On a real phone `localhost` is the phone
itself, so:

University Wi-Fi (eduroam) blocks the phone from reaching the Mac directly and iOS blocks plain `http://`,
so use a free HTTPS tunnel:

1. `brew install cloudflared`, then `cloudflared tunnel --url http://localhost:8000` and leave it running.
   It prints an address like `https://something.trycloudflare.com` (it changes every time you start it,
   and anyone who has it can reach your dev backend while it runs).
2. `cp ios/Config/Local.xcconfig.example ios/Config/Local.xcconfig` and put that address in it.
   `Local.xcconfig` is git-ignored.
3. Check: `curl https://something.trycloudflare.com/health` returns `{"status":"ok"}`.
4. In Xcode: Clean (Cmd+Shift+K), then Run on the phone.

## Layout

- `ios/` SwiftUI app (`project.yml` is the XcodeGen spec)
- `backend/` FastAPI service
- `db/migrations/` Flyway SQL migrations (`V<n>__<name>.sql`)
- `db/seed/` development-only seed data
- `docs/` design specs and plans
