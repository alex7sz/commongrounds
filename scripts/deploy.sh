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
gcloud run deploy api --project=$PROJECT --region=$REGION --image="$API_IMAGE"

echo "==> Health check"
curl -fsS "$(gcloud run services describe api --project=$PROJECT --region=$REGION --format='value(status.url)')/health"
echo
