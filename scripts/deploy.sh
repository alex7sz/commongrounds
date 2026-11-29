#!/usr/bin/env bash
# Deploys the current commit to GCP: builds and pushes the backend and migration images,
# runs the Flyway migrations as the Cloud Run Job "migrate", then deploys the Cloud Run service "api".
# Stops before deploying if the migrations fail.
set -euo pipefail

PROJECT=hackatum-2026
REGION=europe-west1
REGISTRY=$REGION-docker.pkg.dev/$PROJECT/backend

cd "$(dirname "$0")/.."

if [[ -n "$(git status --porcelain)" ]]; then
  echo "Working tree has uncommitted changes; commit or stash them first so the image tag matches the code." >&2
  exit 1
fi

TAG=$(git rev-parse --short HEAD)
API_IMAGE=$REGISTRY/api:$TAG
MIGRATE_IMAGE=$REGISTRY/migrate:$TAG

echo "==> Building and pushing images ($TAG)"
docker build --platform linux/amd64 -t "$API_IMAGE" backend
docker build --platform linux/amd64 -t "$MIGRATE_IMAGE" db
docker push "$API_IMAGE"
docker push "$MIGRATE_IMAGE"

echo "==> Running migrations"
gcloud run jobs update migrate --project=$PROJECT --region=$REGION --image="$MIGRATE_IMAGE"
gcloud run jobs execute migrate --project=$PROJECT --region=$REGION --wait

echo "==> Deploying api"
# Optional email server: with SMTP_HOST (+ SMTP_USERNAME, SMTP_PASSWORD, EMAIL_FROM) in the environment the service
# sends confirmation and reset mails. Without it signup works without email. "^|^" lets values contain commas, spaces and "@" (email addresses).
MAIL_ARGS=()
if [[ -n "${SMTP_HOST:-}" ]]; then
  MAIL_ARGS=(--update-env-vars "^|^SMTP_HOST=$SMTP_HOST|SMTP_PORT=${SMTP_PORT:-587}|SMTP_USERNAME=${SMTP_USERNAME:-}|SMTP_PASSWORD=${SMTP_PASSWORD:-}|EMAIL_FROM=${EMAIL_FROM:-}|REQUIRE_EMAIL_VERIFICATION=${REQUIRE_EMAIL_VERIFICATION:-}|PUBLIC_BASE_URL=${PUBLIC_BASE_URL:-}")
fi
gcloud run deploy api --project=$PROJECT --region=$REGION --image="$API_IMAGE" ${MAIL_ARGS[@]+"${MAIL_ARGS[@]}"}

echo "==> Health check"
curl -fsS "$(gcloud run services describe api --project=$PROJECT --region=$REGION --format='value(status.url)')/health"
echo
