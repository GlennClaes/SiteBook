#!/usr/bin/env bash
# Snelle rooktest na een uitrol. Controleert de belangrijkste dingen in een paar seconden.
#
#   ./scripts/smoke-test.sh https://test.werfboek.be [verwachte-versie]

source "$(dirname "$0")/lib/common.sh"
vereist curl jq

URL="${1:?Gebruik: smoke-test.sh <url> [versie]}"
VERWACHT="${2:-}"
fouten=0

check() {
  # check "omschrijving" commando...
  local wat="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$wat"; else warn "MISLUKT: $wat"; fouten=$((fouten+1)); fi
}

check "Health live"                 curl -fsS --max-time 10 "$URL/api/health/live"
check "Health ready (db, opslag)"   curl -fsS --max-time 10 "$URL/api/health/ready"
check "Startpagina laadt"           bash -c "curl -fsS --max-time 10 '$URL/' | grep -qi '<div id=\"root\"'"
check "PWA-manifest aanwezig"       curl -fsS --max-time 10 "$URL/manifest.webmanifest"
check "Niet ingelogd → 401"         bash -c "[[ \$(curl -s -o /dev/null -w '%{http_code}' '$URL/api/projecten') == 401 ]]"
check "Security-headers"            bash -c "curl -sI '$URL/' | grep -qi 'x-content-type-options: nosniff'"

if [[ -n "$VERWACHT" ]]; then
  echte="$(curl -fsS --max-time 10 "$URL/api/version" | jq -r .versie 2>/dev/null || true)"
  if [[ "$echte" == "$VERWACHT" ]]; then ok "Versie is $VERWACHT"; else warn "Versie is '$echte', verwacht '$VERWACHT'"; fouten=$((fouten+1)); fi
fi

[[ $fouten -eq 0 ]] || die "$fouten rooktest(en) mislukt"
ok "Rooktest geslaagd voor $URL"
