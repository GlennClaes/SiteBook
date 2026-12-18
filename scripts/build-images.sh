#!/usr/bin/env bash
# Bouwt de Docker-images en zet ze in de registry.
#
#   ./scripts/build-images.sh <tag> [--push] [--scan]
#   ./scripts/build-images.sh --hertag <bron-tag> <doel-tag>     (bv. commit-sha → v1.4.0)
#
# Images: werfboek-api, werfboek-worker, werfboek-migrate, werfboek-web
# REGISTRY uit de omgeving, standaard ghcr.io/glennclaes (GHCR wil kleine letters)

source "$(dirname "$0")/lib/common.sh"
vereist docker

REGISTRY="${REGISTRY:-ghcr.io/glennclaes}"
REGISTRY="${REGISTRY,,}"
IMAGES=(api worker migrate web)

if [[ "${1:-}" == "--hertag" ]]; then
  bron="${2:?bron-tag}"; doel="${3:?doel-tag}"
  for i in "${IMAGES[@]}"; do
    docker buildx imagetools create -t "$REGISTRY/werfboek-$i:$doel" "$REGISTRY/werfboek-$i:$bron"
  done
  ok "Images $bron hertagd als $doel"
  exit 0
fi

TAG="${1:?Gebruik: build-images.sh <tag> [--push] [--scan]}"; shift
PUSH=0; SCAN=0
for a in "$@"; do
  case "$a" in --push) PUSH=1 ;; --scan) SCAN=1 ;; *) die "Onbekende optie $a" ;; esac
done

BOUWDATUM="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
COMMIT="$(git_sha)"

bouw() {
  # bouw <naam> <dockerfile> [target]
  local naam="$1" df="$2" target="${3:-}"
  local args=(build -f "$WB_ROOT/deploy/docker/$df"
    --build-arg "WERFBOEK_VERSIE=$TAG" --build-arg "WERFBOEK_COMMIT=$COMMIT" --build-arg "BOUWDATUM=$BOUWDATUM"
    --label "org.opencontainers.image.revision=$COMMIT" --label "org.opencontainers.image.version=$TAG"
    -t "$REGISTRY/werfboek-$naam:$TAG")
  [[ -n "$target" ]] && args+=(--target "$target")
  log "Bouwen: werfboek-$naam:$TAG"
  docker "${args[@]}" "$WB_ROOT"
}

bouw api     backend.Dockerfile api
bouw worker  backend.Dockerfile worker
bouw migrate backend.Dockerfile migrate
bouw web     web.Dockerfile

if [[ $SCAN -eq 1 ]]; then
  titel "Trivy-beveiligingsscan"
  for i in "${IMAGES[@]}"; do
    docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v trivy-cache:/root/.cache \
      aquasec/trivy:latest image --quiet --exit-code 1 --severity CRITICAL --ignore-unfixed \
      "$REGISTRY/werfboek-$i:$TAG"
  done
  ok "Geen kritieke kwetsbaarheden"
fi

if [[ $PUSH -eq 1 ]]; then
  for i in "${IMAGES[@]}"; do docker push -q "$REGISTRY/werfboek-$i:$TAG"; done
  ok "Gepusht naar $REGISTRY"
fi
