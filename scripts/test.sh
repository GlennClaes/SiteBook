#!/usr/bin/env bash
# Alle tests, lokaal én in CI.
#
#   ./scripts/test.sh unit          backend unit (Domain + Application) + architectuur
#   ./scripts/test.sh integratie    backend integratie (Testcontainers, Docker nodig)
#   ./scripts/test.sh backend       unit + integratie, met dekking
#   ./scripts/test.sh frontend      lint + typecheck + Vitest (met dekking)
#   ./scripts/test.sh e2e [URL]     Playwright tegen URL (standaard: lokale stack via dev.sh up)
#   ./scripts/test.sh scripts       bash -n + shellcheck op alle scripts
#   ./scripts/test.sh all           alles behalve e2e tegen een externe URL
#
# Resultaten en dekking komen in ./artifacts/

source "$(dirname "$0")/lib/common.sh"

ART="$WB_ROOT/artifacts"
mkdir -p "$ART/test-results" "$ART/coverage"

dotnet_test() {
  # dotnet_test <filter-naam> <projecten...>
  local naam="$1"; shift
  vereist dotnet
  local p
  for p in "$@"; do
    log "dotnet test $p"
    dotnet test "$WB_ROOT/backend/tests/$p" -c Release \
      --logger "trx;LogFileName=${p}.trx" --results-directory "$ART/test-results" \
      --collect:"XPlat Code Coverage" \
      -- DataCollectionRunSettings.DataCollector.Configuration.Format=opencover
  done
  ok "Backend $naam geslaagd"
}

backend_build() {
  vereist dotnet
  log "Backend bouwen (warnings = errors)"
  dotnet build "$WB_ROOT/backend/Werfboek.slnx" -c Release -warnaserror
}

unit() {
  backend_build
  dotnet_test unit Werfboek.Domain.Tests Werfboek.Application.Tests Werfboek.Architecture.Tests
}

integratie() {
  vereist docker
  docker info >/dev/null 2>&1 || die "Docker draait niet (nodig voor Testcontainers)."
  backend_build
  dotnet_test integratie Werfboek.Infrastructure.Tests Werfboek.Api.Tests
}

verzamel_dekking() {
  # Alle coverage.opencover.xml-bestanden naar één map, voor SonarQube
  find "$ART/test-results" -name 'coverage.opencover.xml' -print0 |
    while IFS= read -r -d '' f; do
      cp "$f" "$ART/coverage/$(basename "$(dirname "$f")").opencover.xml"
    done
}

frontend() {
  vereist npm
  cd "$WB_ROOT/frontend"
  [[ -d node_modules ]] || npm ci
  log "ESLint";     npm run lint
  log "TypeScript"; npm run typecheck
  log "Vitest";     npm run test:coverage
  cp -f coverage/lcov.info "$ART/coverage/frontend.lcov.info" 2>/dev/null || true
  ok "Frontend geslaagd"
}

e2e() {
  vereist docker npm
  local url="${1:-}"
  local gestart=0
  if [[ -z "$url" ]]; then
    "$WB_ROOT/scripts/dev.sh" up
    "$WB_ROOT/scripts/dev.sh" seed
    url="http://localhost:8080"
    gestart=1
  fi
  cd "$WB_ROOT/frontend"
  [[ -d node_modules ]] || npm ci
  local pw_versie
  pw_versie="$(node -p "require('@playwright/test/package.json').version")"
  log "Playwright $pw_versie tegen $url"
  # In de officiële Playwright-container: geen browsers installeren op de runner nodig
  local rc=0
  docker run --rm --network host --ipc=host \
    -e "E2E_BASE_URL=$url" -e "CI=${CI:-}" -e "E2E_SMOKE=${E2E_SMOKE:-}" \
    -v "$WB_ROOT/frontend:/work" -w /work \
    "mcr.microsoft.com/playwright:v${pw_versie}-noble" \
    npx playwright test --reporter=line,html || rc=$?
  mkdir -p "$ART/playwright-report"
  cp -R playwright-report/. "$ART/playwright-report/" 2>/dev/null || true
  [[ $gestart -eq 1 && "${WB_HOUD_STACK:-0}" != "1" ]] && "$WB_ROOT/scripts/dev.sh" down
  [[ $rc -eq 0 ]] || die "E2E-tests gefaald (rapport: artifacts/playwright-report/index.html)"
  ok "E2E geslaagd"
}

scripts_check() {
  local f fouten=0
  while IFS= read -r -d '' f; do
    bash -n "$f" || fouten=1
  done < <(find "$WB_ROOT/scripts" -name '*.sh' -print0)
  if command -v shellcheck >/dev/null; then
    find "$WB_ROOT/scripts" -name '*.sh' -print0 | xargs -0 shellcheck -x -S warning || fouten=1
  else
    warn "shellcheck niet geïnstalleerd: alleen syntaxcontrole gedaan"
  fi
  [[ $fouten -eq 0 ]] || die "Fouten in scripts"
  ok "Scripts in orde"
}

case "${1:-}" in
  unit)       unit; verzamel_dekking ;;
  integratie) integratie; verzamel_dekking ;;
  backend)    unit; dotnet_test integratie Werfboek.Infrastructure.Tests Werfboek.Api.Tests; verzamel_dekking ;;
  frontend)   frontend ;;
  e2e)        e2e "${2:-}" ;;
  scripts)    scripts_check ;;
  all)        scripts_check; unit; dotnet_test integratie Werfboek.Infrastructure.Tests Werfboek.Api.Tests
              verzamel_dekking; frontend; e2e ;;
  *)          sed -n '2,12p' "$0"; exit 1 ;;
esac
