#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

if [ ! -f .env ]; then
  echo "First: cp .env.example .env  and fill every CHANGE_ME (domains, passwords, keys)." >&2
  exit 1
fi
for d in backend landing dashboard console; do
  [ -d "$d" ] || { echo "Missing ./$d — unzip the four APPIDO packages into this folder (see START-HERE.md)." >&2; exit 1; }
done

COMPOSE="docker compose -f docker-compose.prod.yml"
echo "==> Building images + starting the stack (migrations + owner are created automatically)…"
$COMPOSE up -d --build

echo
echo "==> Status:"
$COMPOSE ps
echo
echo "Caddy is now provisioning TLS certificates (this can take ~1 minute on first run)."
echo "When ready:"
echo "  • Landing : https://$(grep -E '^WWW_DOMAIN=' .env | cut -d= -f2)"
echo "  • Dashboard (tenants sign up here): https://$(grep -E '^APP_DOMAIN=' .env | cut -d= -f2)"
echo "  • Owner console (your login): https://$(grep -E '^CONSOLE_DOMAIN=' .env | cut -d= -f2)"
echo "  • API health: https://$(grep -E '^API_DOMAIN=' .env | cut -d= -f2)/health"
echo
echo "Logs:    $COMPOSE logs -f core-api workers"
echo "Stop:    $COMPOSE down       (data persists in volumes)"
