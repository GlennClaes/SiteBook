#!/usr/bin/env bash
# Maakt een nieuwe release en zet die daarmee in productie.
# Draai op je eigen pc, op de branch main.
#
#   ./scripts/release.sh patch      v1.4.0 → v1.4.1   (bugfix)
#   ./scripts/release.sh minor      v1.4.0 → v1.5.0   (nieuwe functie)
#   ./scripts/release.sh major      v1.4.0 → v2.0.0   (grote wijziging)
#
# Controleert eerst dat:
#   - je werkmap schoon is en gelijk met origin/main
#   - de pipeline voor deze commit volledig groen is (gh CLI). Die pipeline bevat ook de
#     uitrol naar test en de rooktests daar, dus groen = getest op test.werfboek.be
# Pas dan wordt de tag gemaakt en gepusht → .github/workflows/release.yml rolt uit naar prod.

source "$(dirname "$0")/lib/common.sh"
vereist git gh

SOORT="${1:?Gebruik: release.sh patch|minor|major}"

cd "$WB_ROOT"
[[ "$(git rev-parse --abbrev-ref HEAD)" == "main" ]] || die "Je moet op main staan."
git fetch --tags --quiet origin
[[ -z "$(git status --porcelain)" ]] || die "Je werkmap is niet schoon."
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || die "main is niet gelijk met origin/main (git pull / git push)."

sha="$(git rev-parse --short=12 HEAD)"

titel "Controles voor $sha"
status="$(gh run list --branch main --commit "$(git rev-parse HEAD)" --workflow pipeline.yml --json conclusion -q '.[0].conclusion')"
[[ "$status" == "success" ]] || die "Pipeline voor deze commit is niet groen (status: ${status:-onbekend})."
ok "Pipeline groen (gebouwd, getest, SonarQube OK, uitgerold en rooktest OK op test)"

laatste="$(git tag -l 'v*' --sort=-v:refname | head -n1)"
laatste="${laatste:-v0.0.0}"
IFS=. read -r ma mi pa <<<"${laatste#v}"
case "$SOORT" in
  patch) pa=$((pa+1)) ;;
  minor) mi=$((mi+1)); pa=0 ;;
  major) ma=$((ma+1)); mi=0; pa=0 ;;
  *) die "Kies patch, minor of major." ;;
esac
nieuw="v${ma}.${mi}.${pa}"

echo
echo "Wijzigingen sinds $laatste:"
git log --oneline "${laatste}..HEAD" 2>/dev/null | sed 's/^/  /' || git log --oneline -n 20 | sed 's/^/  /'
echo
bevestig "Release $nieuw ($sha) maken en naar PRODUCTIE sturen?" || exit 0

git tag -a "$nieuw" -m "Werfboek $nieuw"
git push origin "$nieuw"
ok "Tag $nieuw gepusht. Volg de uitrol: gh run watch \$(gh run list --workflow release.yml -L1 --json databaseId -q '.[0].databaseId')"
