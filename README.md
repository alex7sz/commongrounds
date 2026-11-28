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
docker compose logs flyway     # expect "Successfully applied 1 migration"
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

## Configuration

- The compose DB credentials (`app` / `app` / `app`) are fixed dev values in `docker-compose.yml`.
- Compose reads `.env` for `DB_PORT`, `JWT_SECRET` and `APPLE_BUNDLE_ID`. Set a real `JWT_SECRET`.
- `APPLE_BUNDLE_ID` must equal the iOS bundle ID in Xcode (`ios/project.yml`), because Apple sets
  the identity token audience to it; otherwise sign-in returns 401.

## iOS

```bash
cd ios && xcodegen generate
```

Then open `ios/CommunityApp.xcodeproj` and:

- Set your Apple developer team (`DEVELOPMENT_TEAM`) and your bundle ID
  (`PRODUCT_BUNDLE_IDENTIFIER`) in `ios/project.yml`, and regenerate. The bundle ID must equal
  `APPLE_BUNDLE_ID`.
- Enable the Sign in with Apple capability for your team in Xcode.
- `AppConfig.baseURL` (`ios/CommunityApp/Core/AppConfig.swift`) is `http://localhost:8000`, which
  only works in the simulator. For a physical device, set it to your Mac's LAN address and change
  the App Transport Security exception in `ios/project.yml` (currently `localhost` only) to that host.

## Layout

- `ios/` SwiftUI app (`project.yml` is the XcodeGen spec)
- `backend/` FastAPI service
- `db/migrations/` Flyway SQL migrations (`V<n>__<name>.sql`)
- `docs/` design specs and plans
