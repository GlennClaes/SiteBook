#!/usr/bin/env bash
# Back-up van de database en de bestanden (foto's, PDF's) op test of prod.
#
#   ./scripts/backup.sh                       dagelijkse back-up (via cron, zie hieronder)
#   ./scripts/backup.sh --label pre-deploy-v1.4.0
#   ./scripts/backup.sh --offsite             daarna ook versleuteld naar buitenshuis (restic)
#
# Cron (als deploy, ingesteld door bootstrap.sh):  15 2 * * *  /opt/werfboek/scripts/backup.sh --offsite >> /opt/werfboek/backups/backup.log 2>&1
#
# Bewaart lokaal 30 dagen. Proxmox maakt daarnaast elke nacht een back-up van de hele VM.

source "$(dirname "$0")/lib/common.sh"
vereist docker

BASIS="${WERFBOEK_BASIS:-/opt/werfboek}"
laad_env "$BASIS/.env"
DOEL="$BASIS/backups"
LABEL="dagelijks"; OFFSITE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --label) LABEL="$2"; shift 2 ;;
    --offsite) OFFSITE=1; shift ;;
    *) die "Onbekende optie: $1" ;;
  esac
done

container() {
  docker ps -q -f "label=com.docker.compose.project=werfboek" -f "label=com.docker.compose.service=$1" | head -n1
}

PG="$(container postgres)"
[[ -n "$PG" ]] || die "PostgreSQL-container draait niet."

stempel="$(date +%Y%m%d-%H%M%S)"
dump="$DOEL/werfboek-${stempel}-${LABEL}.dump"

log "Database → $dump"
docker exec "$PG" pg_dump -U "$POSTGRES_USER" -d werfboek -Fc > "$dump"
[[ -s "$dump" ]] || die "Lege dump!"
# Snelle controle dat de dump leesbaar is
docker exec -i "$PG" pg_restore --list < "$dump" >/dev/null || die "Dump is niet leesbaar!"

log "Bestanden → $DOEL/bestanden-${stempel}.tar.gz"
docker run --rm -v werfboek_bestanden:/data:ro -v "$DOEL":/backup alpine \
  tar czf "/backup/bestanden-${stempel}.tar.gz" -C /data .

find "$DOEL" -name 'werfboek-*-dagelijks.dump' -mtime +30 -delete
find "$DOEL" -name 'werfboek-*-pre-deploy-*.dump' -mtime +90 -delete
find "$DOEL" -name 'bestanden-*.tar.gz' -mtime +14 -delete

if [[ $OFFSITE -eq 1 && -z "${RESTIC_REPOSITORY:-}" ]]; then
  warn "RESTIC_REPOSITORY is niet ingesteld: geen back-up buitenshuis. Vul het in .env in!"
elif [[ $OFFSITE -eq 1 ]]; then
  : "${RESTIC_PASSWORD:?Zet RESTIC_PASSWORD in .env}"
  log "Versleuteld naar buitenshuis (restic)"
  docker run --rm --env-file "$BASIS/.env" -v "$DOEL":/backups:ro -v restic-cache:/root/.cache \
    restic/restic:latest backup /backups --tag werfboek --host "$(hostname)"
  docker run --rm --env-file "$BASIS/.env" -v restic-cache:/root/.cache \
    restic/restic:latest forget --tag werfboek --keep-daily 14 --keep-weekly 8 --keep-monthly 12 --prune
fi

ok "Back-up klaar: $(du -h "$dump" | cut -f1)"
