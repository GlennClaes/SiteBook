#!/usr/bin/env bash
# Zet een back-up terug. Stopt api en worker, herstelt de database (en optioneel bestanden),
# en start opnieuw.
#
#   ./scripts/restore.sh /opt/werfboek/backups/werfboek-20261218-021500-dagelijks.dump
#   ./scripts/restore.sh <dump> --bestanden /opt/werfboek/backups/bestanden-20261218-021500.tar.gz
#
# TIP: oefen dit maandelijks op de test-VM. Kopieer daarvoor NOOIT echte klantgegevens
# naar test zonder ze eerst te anonimiseren (AVG/GDPR).

source "$(dirname "$0")/lib/common.sh"
vereist docker

BASIS="${WERFBOEK_BASIS:-/opt/werfboek}"
laad_env "$BASIS/.env"
DUMP="${1:?Gebruik: restore.sh <dump> [--bestanden <tar.gz>]}"; shift
TAR=""
[[ "${1:-}" == "--bestanden" ]] && TAR="${2:?pad naar tar.gz}"
[[ -f "$DUMP" ]] || die "$DUMP bestaat niet."

HUIDIGE="$(cat "$BASIS/state/huidige")"
compose() { WERFBOEK_VERSIE="$HUIDIGE" docker compose -p werfboek --env-file "$BASIS/.env" -f "$BASIS/releases/$HUIDIGE/compose.yml" "$@"; }

warn "Dit OVERSCHRIJFT de database van '${WERFBOEK_OMGEVING}' met $DUMP"
bevestig "Doorgaan?" || exit 0

log "Veiligheidsback-up van de huidige toestand"
"$WB_ROOT/scripts/backup.sh" --label "voor-restore"

log "api, worker en web stoppen"
compose stop api worker web

PG="$(docker ps -q -f label=com.docker.compose.project=werfboek -f label=com.docker.compose.service=postgres)"
log "Database herstellen"
docker exec -i "$PG" pg_restore -U "$POSTGRES_USER" -d werfboek --clean --if-exists --no-owner --single-transaction < "$DUMP"

if [[ -n "$TAR" ]]; then
  log "Bestanden herstellen"
  docker run --rm -v werfboek_bestanden:/data -v "$(dirname "$TAR")":/backup:ro alpine \
    sh -c "rm -rf /data/* && tar xzf /backup/$(basename "$TAR") -C /data"
fi

log "Opnieuw starten"
compose up -d api worker web
wacht_op_url "http://127.0.0.1:${WEB_POORT_LOKAAL:-8080}/api/health/ready" 120 || die "Niet gezond na herstel."
ok "Herstel voltooid"
