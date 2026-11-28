#!/usr/bin/env bash
# Rebuilds the local stack from scratch: drops the local database, runs all migrations, loads the dev seed.
# Local only (docker compose); it never touches the cloud database.
set -euo pipefail
cd "$(dirname "$0")/.."

docker compose down -v
docker compose up -d --build
docker compose wait flyway >/dev/null
docker compose exec -T db psql -U app -q -1 -v ON_ERROR_STOP=1 < db/seed/dev.sql
until curl -fsS localhost:8000/health >/dev/null 2>&1; do sleep 1; done
echo "Local stack ready at http://localhost:8000 (seeded, dev login on)"
