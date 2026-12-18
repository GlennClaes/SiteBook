#!/usr/bin/env bash
# Rolt een versie uit op test of prod, met automatisch terugrollen bij een fout.
# Draait OP DE DOEL-VM als gebruiker 'deploy' (meestal via scripts/remote.sh vanuit GitHub Actions).
#
#   ./scripts/deploy.sh test 3f9c2a1b7d4e
#   ./scripts/deploy.sh prod v1.4.0
#   ./scripts/deploy.sh prod --rollback        (terug naar de vorige versie)
#   ./scripts/deploy.sh prod --status          (welke versie draait er?)
#
# Verwacht: /opt/werfboek/.env  (zie deploy/env/server.env.example)

source "$(dirname "$0")/lib/common.sh"
vereist docker curl flock

OMGEVING="${1:?Gebruik: deploy.sh <test|prod> <versie|--rollback|--status>}"
ACTIE="${2:?Geef een versie, --rollback of --status}"
[[ "$OMGEVING" =~ ^(test|prod)$ ]] || die "Omgeving moet test of prod zijn."

BASIS="${WERFBOEK_BASIS:-/opt/werfboek}"
STATE="$BASIS/state"
ENV_FILE="$BASIS/.env"
[[ -f "$ENV_FILE" ]] || die "$ENV_FILE ontbreekt. Kopieer deploy/env/server.env.example en vul in."
laad_env "$ENV_FILE"
[[ "${WERFBOEK_OMGEVING:-}" == "$OMGEVING" ]] || die "Deze server is '${WERFBOEK_OMGEVING:-?}', niet '$OMGEVING'. Uitrol geweigerd."

huidige()  { cat "$STATE/huidige" 2>/dev/null || true; }
vorige()   { cat "$STATE/vorige"  2>/dev/null || true; }

compose() {
  # compose <versie> <args...>  → docker compose met de compose-bestanden van die release
  local v="$1"; shift
  WERFBOEK_VERSIE="$v" docker compose -p werfboek \
    --env-file "$ENV_FILE" -f "$BASIS/releases/$v/compose.yml" "$@"
}

health_url="http://127.0.0.1:${WEB_POORT_LOKAAL:-8080}/api/health/ready"

start_versie() {
  # start_versie <versie>  → images ophalen, migreren, starten, gezondheid controleren
  # Let op: binnen een functie die met '||' wordt aangeroepen staat 'set -e' uit,
  # daarom heeft elke stap een expliciete '|| return <code>'.
  local v="$1"
  log "Images ophalen voor $v"
  compose "$v" pull --quiet migrate api worker web || return 5
  log "Databasemigraties ($v)"
  compose "$v" up -d --wait postgres || return 6
  compose "$v" run --rm migrate || return 10
  log "Starten ($v)"
  compose "$v" up -d --remove-orphans api worker web cloudflared || return 20
  log "Wachten op $health_url"
  wacht_op_url "$health_url" 120 || return 20
  "$WB_ROOT/scripts/smoke-test.sh" "http://127.0.0.1:${WEB_POORT_LOKAAL:-8080}" "$v" || return 30
}

# Nooit twee uitrollen tegelijk
exec 9>"$STATE/deploy.lock"
flock -n 9 || die "Er loopt al een uitrol op deze server."

case "$ACTIE" in
  --status)
    echo "Omgeving: $OMGEVING"
    echo "Huidige:  $(huidige)"
    echo "Vorige:   $(vorige)"
    h="$(huidige)"; [[ -n "$h" ]] && compose "$h" ps
    exit 0
    ;;
  --rollback)
    doel="$(vorige)"
    [[ -n "$doel" ]] || die "Geen vorige versie bekend."
    titel "Terugrollen $OMGEVING naar $doel"
    bevestig "Terugrollen naar $doel?" || exit 0
    compose "$doel" up -d --remove-orphans api worker web cloudflared
    wacht_op_url "$health_url" 120 || die "Ook $doel komt niet gezond op. Kijk naar de logs!"
    echo "$(huidige)" > "$STATE/vorige"
    echo "$doel" > "$STATE/huidige"
    ok "Teruggerold naar $doel"
    exit 0
    ;;
esac

VERSIE="$ACTIE"
[[ "$VERSIE" =~ ^[A-Za-z0-9._-]+$ ]] || die "Ongeldige versie: $VERSIE"
OUD="$(huidige)"

titel "Uitrol $OMGEVING: ${OUD:-<geen>} → $VERSIE"

# 1. Compose-bestanden van deze versie vastleggen (zodat terugrollen exact de oude config gebruikt)
mkdir -p "$BASIS/releases/$VERSIE"
cp "$WB_ROOT/deploy/compose.yml" "$BASIS/releases/$VERSIE/compose.yml"
cp -R "$WB_ROOT/deploy/postgres" "$BASIS/releases/$VERSIE/"
# Scripts ook naar /opt/werfboek, zodat back-up (cron), terugrollen en herstel zonder repo werken
if [[ "$WB_ROOT" != "$BASIS" ]]; then
  rm -rf "$BASIS/scripts.nieuw" && cp -R "$WB_ROOT/scripts" "$BASIS/scripts.nieuw"
  rm -rf "$BASIS/scripts" && mv "$BASIS/scripts.nieuw" "$BASIS/scripts"
  mkdir -p "$BASIS/deploy" && cp -R "$WB_ROOT/deploy/." "$BASIS/deploy/"
fi

# 2. Back-up vóór elke uitrol op prod (en op test als er al iets draait)
if [[ -n "$OUD" ]]; then
  "$WB_ROOT/scripts/backup.sh" --label "pre-deploy-$VERSIE"
fi

# 3. Starten met automatisch terugrollen
rc=0
start_versie "$VERSIE" || rc=$?
if [[ $rc -ne 0 ]]; then
  case $rc in
    5)  warn "Images konden niet opgehaald worden (registry bereikbaar? versie gebouwd?)." ;;
    6)  warn "Database kwam niet op." ;;
    10) warn "Migratie gefaald. De oude versie draait nog." ;;
    20) warn "Nieuwe versie wordt niet gezond." ;;
    30) warn "Rooktest gefaald." ;;
    *)  warn "Onbekende fout ($rc)." ;;
  esac
  if [[ -n "$OUD" && $rc -ge 20 ]]; then
    warn "Automatisch terugrollen naar $OUD"
    compose "$OUD" up -d --remove-orphans api worker web cloudflared
    wacht_op_url "$health_url" 120 && ok "Terug op $OUD" || warn "Terugrollen niet gezond! Handmatig ingrijpen."
  fi
  die "Uitrol van $VERSIE mislukt."
fi

# 4. Vastleggen en opruimen
[[ -n "$OUD" && "$OUD" != "$VERSIE" ]] && echo "$OUD" > "$STATE/vorige"
echo "$VERSIE" > "$STATE/huidige"
echo "$(date -Iseconds) $OMGEVING $VERSIE" >> "$STATE/geschiedenis.log"

# Oude releases opruimen: houd de laatste 10
find "$BASIS/releases" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %p\n' | sort -rn | tail -n +11 | cut -d' ' -f2- |
  while read -r d; do rm -rf "$d"; done
docker image prune -af --filter "until=336h" >/dev/null || true

ok "$OMGEVING draait nu $VERSIE"
