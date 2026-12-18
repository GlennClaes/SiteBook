#!/usr/bin/env bash
# Genereert de TypeScript-types voor de frontend uit de OpenAPI-beschrijving van de backend.
# Zo kunnen frontend en backend nooit uit elkaar lopen.
#
#   ./scripts/gen-api.sh            (backend moet lokaal draaien: ./scripts/dev.sh up of dev.sh api)
#   ./scripts/gen-api.sh --check    faalt als de gegenereerde types verouderd zijn (voor CI)

source "$(dirname "$0")/lib/common.sh"
vereist npx curl

API_URL="${API_URL:-http://localhost:8080}"
UIT="$WB_ROOT/frontend/src/lib/api/generated/schema.d.ts"
mkdir -p "$(dirname "$UIT")"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
curl -fsS "$API_URL/api/openapi/v1.json" -o "$tmp" || die "Kon OpenAPI niet ophalen op $API_URL. Draait de backend?"

cd "$WB_ROOT/frontend"
if [[ "${1:-}" == "--check" ]]; then
  nieuw="$(mktemp)"
  npx --yes openapi-typescript "$tmp" -o "$nieuw" >/dev/null
  diff -q "$nieuw" "$UIT" >/dev/null || die "API-types zijn verouderd. Draai ./scripts/gen-api.sh en commit het resultaat."
  ok "API-types zijn up-to-date"
else
  npx --yes openapi-typescript "$tmp" -o "$UIT"
  ok "Types geschreven naar ${UIT#"$WB_ROOT"/}"
fi
