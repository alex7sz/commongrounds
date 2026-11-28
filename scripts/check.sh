#!/usr/bin/env bash
# The harness: everything an agent (or a person) runs before calling a change done.
#   1. backend tests (need the local Postgres: docker compose up -d db flyway)
#   2. end-to-end smoke test against the running local backend (docker compose up -d --build)
#   3. iOS build for the simulator (skipped when Xcode is not installed)
# Usage: scripts/check.sh [--skip-ios]
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> Backend tests"
(cd backend && uv run pytest -q -p no:warnings)

echo "==> End-to-end smoke test (${API_BASE_URL:-http://localhost:8000})"
uv run --project backend python scripts/smoke.py

if [[ "${1:-}" != "--skip-ios" ]] && command -v xcodebuild >/dev/null; then
  echo "==> iOS build"
  (cd ios && xcodebuild -project CommonGrounds.xcodeproj -scheme CommonGrounds \
    -destination 'generic/platform=iOS Simulator' -quiet build CODE_SIGNING_ALLOWED=NO)
fi
echo "==> All checks passed"
