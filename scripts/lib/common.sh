#!/usr/bin/env bash
# Gedeelde functies voor alle Werfboek-scripts. Gebruik: source "$(dirname "$0")/lib/common.sh"
# shellcheck disable=SC2034

set -Eeuo pipefail

# Map van de repository (werkt ook als het script via een symlink wordt gestart)
WB_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

if [[ -t 1 ]]; then
  _c_reset=$'\033[0m'; _c_blauw=$'\033[34m'; _c_groen=$'\033[32m'; _c_geel=$'\033[33m'; _c_rood=$'\033[31m'; _c_vet=$'\033[1m'
else
  _c_reset=""; _c_blauw=""; _c_groen=""; _c_geel=""; _c_rood=""; _c_vet=""
fi

log()   { printf '%s[%s]%s %s\n' "$_c_blauw" "$(date +%H:%M:%S)" "$_c_reset" "$*"; }
ok()    { printf '%s✔%s %s\n' "$_c_groen" "$_c_reset" "$*"; }
warn()  { printf '%s!%s %s\n' "$_c_geel" "$_c_reset" "$*" >&2; }
die()   { printf '%s✘ %s%s\n' "$_c_rood" "$*" "$_c_reset" >&2; exit 1; }
titel() { printf '\n%s== %s ==%s\n' "$_c_vet" "$*" "$_c_reset"; }

trap 'die "Fout op regel $LINENO in ${BASH_SOURCE[0]##*/} (commando: $BASH_COMMAND)"' ERR

vereist() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die "'$cmd' is niet geïnstalleerd. Installeer het eerst."
  done
}

als_root() {
  [[ $EUID -eq 0 ]] || die "Dit script moet als root draaien (gebruik sudo)."
}

bevestig() {
  # bevestig "Vraag?"  → 0 bij ja. Met WB_JA=1 wordt altijd ja geantwoord (voor CI).
  [[ "${WB_JA:-0}" == "1" ]] && return 0
  local antwoord
  read -r -p "$1 [j/N] " antwoord
  [[ "$antwoord" =~ ^[jJyY]$ ]]
}

laad_env() {
  # laad_env bestand  → exporteert alle variabelen uit een .env-bestand
  local bestand="$1"
  [[ -f "$bestand" ]] || die "Configuratiebestand $bestand bestaat niet."
  set -a
  # shellcheck disable=SC1090
  source "$bestand"
  set +a
}

wacht_op_url() {
  # wacht_op_url URL [seconden]  → 0 zodra de URL 200 geeft
  local url="$1" max="${2:-120}" t=0
  until curl -fsS -o /dev/null --max-time 5 "$url"; do
    (( t += 3 ))
    (( t >= max )) && return 1
    sleep 3
  done
}

git_sha() { git -C "$WB_ROOT" rev-parse --short=12 HEAD; }
