#!/usr/bin/env bash
# Starts the Cloud SQL Auth Proxy on localhost:5432, runs Flyway against it, then stops the proxy.
# Arguments are passed to Flyway (default: migrate).
set -euo pipefail

: "${INSTANCE_CONNECTION_NAME:?INSTANCE_CONNECTION_NAME must be set}"

cloud-sql-proxy "$INSTANCE_CONNECTION_NAME" --port 5432 &
proxy_pid=$!
trap 'kill "$proxy_pid" 2>/dev/null || true' EXIT

flyway -connectRetries=10 "$@"
