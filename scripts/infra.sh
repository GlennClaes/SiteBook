#!/usr/bin/env bash
# Maakt de Proxmox-VM's (werfboek-test, werfboek-prod) aan met OpenTofu. Draai op je pc.
#
#   ./scripts/infra.sh plan      wat zou er veranderen?
#   ./scripts/infra.sh apply     VM's aanmaken of bijwerken
#   ./scripts/infra.sh output    IP-adressen tonen
#   ./scripts/infra.sh destroy   alles weg (vraagt bevestiging)
#
# Instellingen: deploy/tofu/terraform.tfvars (zie terraform.tfvars.example).

source "$(dirname "$0")/lib/common.sh"
vereist tofu

DIR="$WB_ROOT/deploy/tofu"
[[ -f "$DIR/terraform.tfvars" ]] || die "Maak eerst $DIR/terraform.tfvars (zie terraform.tfvars.example)."

case "${1:-}" in
  plan|apply|output|destroy)
    tofu -chdir="$DIR" init -input=false >/dev/null
    tofu -chdir="$DIR" "$1"
    if [[ "$1" == "apply" ]]; then warn "Maak een back-up van $DIR/terraform.tfstate (staat niet in Git)."; fi
    ;;
  *) sed -n '2,9p' "$0"; exit 1 ;;
esac
