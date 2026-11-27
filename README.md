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
Check tables: `docker compose exec db psql -U app -c '\dt'`.

## Run tests

Backend tests are added with the backend (Task 2); they will run with `pytest` from `backend/`.

Stop with `docker compose down`.
