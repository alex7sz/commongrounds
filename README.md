# Community app

Neighbourhood anti-loneliness app: SwiftUI iOS client, FastAPI backend, Postgres/PostGIS.

## Layout

- `ios/` SwiftUI app
- `backend/` FastAPI service
- `db/migrations/` Flyway SQL migrations (`V<n>__<name>.sql`)
- `docs/` design specs and plans

## Start the stack

```bash
cp .env.example .env
docker compose up -d db flyway
docker compose logs flyway   # expect "Successfully applied 1 migration"
```

The database is then available at `postgresql://app:app@localhost:5432/app`.

Notes on configuration:

- The compose DB credentials (`app` / `app` / `app`) are fixed local-dev values hard-coded in `docker-compose.yml`; they are not read from `.env`.
- `.env` is only read by the backend (from Task 2) and by compose for `DB_PORT`.
- If host port 5432 is taken, set `DB_PORT` (e.g. `DB_PORT=55432` in `.env`) and use that port in `DATABASE_URL` on the host, e.g. `postgresql://app:app@localhost:55432/app`.
Check tables: `docker compose exec db psql -U app -c '\dt'`.

## Run tests

Backend tests are added with the backend (Task 2); they will run with `pytest` from `backend/`.

Stop with `docker compose down`.
