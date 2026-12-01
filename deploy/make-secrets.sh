#!/usr/bin/env bash
# Create the Dependency-Track DB + KEK secrets (random, never in git).
# Idempotent: only creates if missing, so re-runs don't rotate a live DB password.
set -euo pipefail

kubectl create namespace dependency-track --dry-run=client -o yaml | kubectl apply -f -

if ! kubectl -n dependency-track get secret dtrack-db >/dev/null 2>&1; then
  kubectl -n dependency-track create secret generic dtrack-db \
    --from-literal=username=dtrack \
    --from-literal=password="$(openssl rand -hex 24)"
  echo "created secret dtrack-db"
else
  echo "dtrack-db already exists - leaving it (don't rotate a live DB password)"
fi

if ! kubectl -n dependency-track get secret dtrack-kek >/dev/null 2>&1; then
  kubectl -n dependency-track create secret generic dtrack-kek \
    --from-literal=kek="$(openssl rand -base64 32)"
  echo "created secret dtrack-kek"
else
  echo "dtrack-kek already exists - leaving it"
fi
