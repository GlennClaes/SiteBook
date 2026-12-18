#!/usr/bin/env bash
# Lokaal ontwikkelen.
#
#   ./scripts/dev.sh up        volledige stack in Docker (http://localhost:8080, mails: http://localhost:8025)
#   ./scripts/dev.sh db        alleen PostgreSQL + Mailpit (om api/web zelf te draaien)
#   ./scripts/dev.sh api       backend lokaal met hot reload (dotnet watch)
#   ./scripts/dev.sh web       frontend lokaal met hot reload (Vite, http://localhost:5173)
#   ./scripts/dev.sh migrate   databasemigraties uitvoeren
#   ./scripts/dev.sh seed      demo-gegevens laden (2 bedrijven, klanten, offertes)
#   ./scripts/dev.sh logs      logs volgen
#   ./scripts/dev.sh down      alles stoppen (gegevens blijven)
#   ./scripts/dev.sh reset     alles stoppen EN gegevens wissen

source "$(dirname "$0")/lib/common.sh"
vereist docker

COMPOSE=(docker compose -p werfboek-dev --env-file "$WB_ROOT/deploy/env/dev.env"
         -f "$WB_ROOT/deploy/compose.yml" -f "$WB_ROOT/deploy/compose.dev.yml")
DEV_DB="Host=localhost;Port=5432;Database=werfboek;Username=werfboek_migrator;Password=dev_migrator"

case "${1:-}" in
  up)
    "${COMPOSE[@]}" up -d --build postgres mailpit
    "${COMPOSE[@]}" run --rm --build migrate
    "${COMPOSE[@]}" up -d --build api worker web
    wacht_op_url "http://localhost:8080/api/health/ready" 120 || die "API kwam niet op. Bekijk: ./scripts/dev.sh logs"
    ok "Werfboek draait op http://localhost:8080 — mails: http://localhost:8025"
    ;;
  db)
    "${COMPOSE[@]}" up -d postgres mailpit
    ok "PostgreSQL op localhost:5432, Mailpit op http://localhost:8025"
    ;;
  api)
    vereist dotnet
    "${COMPOSE[@]}" up -d postgres mailpit
    cd "$WB_ROOT/backend"
    ASPNETCORE_ENVIRONMENT=Development dotnet watch --project src/Werfboek.Api
    ;;
  web)
    vereist npm
    cd "$WB_ROOT/frontend"
    [[ -d node_modules ]] || npm ci
    npm run dev
    ;;
  migrate)
    vereist dotnet
    cd "$WB_ROOT/backend"
    dotnet tool restore
    dotnet ef database update --project src/Werfboek.Infrastructure --startup-project src/Werfboek.Api --connection "$DEV_DB"
    ok "Database bijgewerkt"
    ;;
  seed)
    "${COMPOSE[@]}" exec api dotnet Werfboek.Api.dll --seed
    ok "Demo-gegevens geladen. Inloggen: eigenaar@demo-tegels.be / Demo!2026"
    ;;
  logs)
    "${COMPOSE[@]}" logs -f --tail 100 "${@:2}"
    ;;
  down)
    "${COMPOSE[@]}" down
    ;;
  reset)
    bevestig "Alle lokale gegevens wissen?" || exit 0
    "${COMPOSE[@]}" down -v
    ok "Lokale omgeving gewist"
    ;;
  *)
    sed -n '2,13p' "$0"; exit 1 ;;
esac
