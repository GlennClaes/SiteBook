#!/usr/bin/env bash
# Werk op een test- of prod-VM via SSH over Tailscale. Gebruikt door de workflows, werkt ook vanaf je pc.
#
#   ./scripts/remote.sh werfboek-test deploy <commit> test 3f9c2a1b7d4e
#   ./scripts/remote.sh werfboek-prod deploy <commit> prod --rollback
#   ./scripts/remote.sh werfboek-test tunnel 8080     (web-poort van de VM op 127.0.0.1:8080, op de achtergrond)
#
# 'deploy' zet de repo op de VM (/opt/werfboek/repo) op <commit> en draait daar scripts/deploy.sh.

source "$(dirname "$0")/lib/common.sh"
vereist ssh

HOST="${1:?Gebruik: remote.sh <host> deploy|tunnel ...}"
ACTIE="${2:?Gebruik: remote.sh <host> deploy|tunnel ...}"
SSH=(ssh -o StrictHostKeyChecking=accept-new -o BatchMode=yes "deploy@$HOST")

case "$ACTIE" in
  deploy)
    REF="${3:?Geef een commit}"; shift 3
    [[ "$REF" =~ ^[0-9a-f]{7,40}$ ]] || die "Ongeldige commit: $REF"
    REPO_URL="$(git -C "$WB_ROOT" remote get-url origin)"
    log "deploy.sh $* op $HOST (commit $REF)"
    "${SSH[@]}" bash -s -- "$REPO_URL" "$REF" "$@" <<'EOF'
set -Eeuo pipefail
url="$1"; ref="$2"; shift 2
r=/opt/werfboek/repo
[[ -d "$r/.git" ]] || git clone --quiet "$url" "$r"
git -C "$r" fetch --quiet --tags origin
git -C "$r" checkout --quiet --detach "$ref"
WB_JA=1 "$r/scripts/deploy.sh" "$@"
EOF
    ;;
  tunnel)
    POORT="${3:-8080}"
    "${SSH[@]}" -f -N -o ExitOnForwardFailure=yes -L "127.0.0.1:$POORT:127.0.0.1:$POORT"
    ok "Tunnel: 127.0.0.1:$POORT → $HOST:$POORT"
    ;;
  *) sed -n '2,8p' "$0"; exit 1 ;;
esac
