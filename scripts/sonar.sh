#!/usr/bin/env bash
# SonarQube Cloud-analyse van backend (C#) en frontend (TypeScript), met dekking.
# Wacht op de quality gate en faalt als die niet gehaald wordt.
# Gratis voor publieke repositories, ook voor pull requests (die worden automatisch herkend in CI).
#
#   SONAR_ORGANIZATION=... SONAR_PROJECT_KEY=... SONAR_TOKEN=... ./scripts/sonar.sh
#
# Draait in CI bij elke pull request en push op main (zie .github/workflows/pipeline.yml).
# In SonarQube Cloud moet "Automatic Analysis" uit staan, anders weigert het de CI-analyse.
#
# De SonarScanner voor .NET analyseert ook de niet-.NET-bestanden onder de basismap
# (sonar.scanner.scanAll), dus de TypeScript van de frontend komt mee in hetzelfde project.
# Mocht je de frontend liever apart zien: maak een tweede project "werfboek-frontend" en
# draai daarvoor de gewone sonar-scanner (Docker-image sonarsource/sonar-scanner-cli).

source "$(dirname "$0")/lib/common.sh"
vereist dotnet npm

: "${SONAR_ORGANIZATION:?Zet SONAR_ORGANIZATION}"
: "${SONAR_TOKEN:?Zet SONAR_TOKEN}"
SONAR_HOST_URL="${SONAR_HOST_URL:-https://sonarcloud.io}"
PROJECT_KEY="${SONAR_PROJECT_KEY:-werfboek}"
VERSIE="${WERFBOEK_VERSIE:-$(git_sha)}"
ART="$WB_ROOT/artifacts"

rm -rf "$ART/test-results" "$ART/coverage"
mkdir -p "$ART/test-results" "$ART/coverage"

# Frontend eerst testen, zodat lcov klaarstaat voor de analyse
"$WB_ROOT/scripts/test.sh" frontend

cd "$WB_ROOT" || exit
dotnet tool restore --tool-manifest backend/.config/dotnet-tools.json

titel "SonarScanner begin"
dotnet tool run --tool-manifest backend/.config/dotnet-tools.json dotnet-sonarscanner begin \
  /k:"$PROJECT_KEY" /o:"$SONAR_ORGANIZATION" /n:"Werfboek" /v:"$VERSIE" \
  /d:sonar.host.url="$SONAR_HOST_URL" \
  /d:sonar.token="$SONAR_TOKEN" \
  /d:sonar.projectBaseDir="$WB_ROOT" \
  /d:sonar.scanner.scanAll=true \
  /d:sonar.qualitygate.wait=true \
  /d:sonar.qualitygate.timeout=600 \
  /d:sonar.cs.opencover.reportsPaths="artifacts/coverage/*.opencover.xml" \
  /d:sonar.cs.vstest.reportsPaths="artifacts/test-results/*.trx" \
  /d:sonar.javascript.lcov.reportPaths="artifacts/coverage/frontend.lcov.info" \
  /d:sonar.exclusions="**/node_modules/**,**/dist/**,**/Migrations/**,**/bin/**,**/obj/**,frontend/src/lib/api/generated/**,artifacts/**,frontend/playwright-report/**" \
  /d:sonar.coverage.exclusions="**/Program.cs,**/Migrations/**,frontend/src/main.tsx,frontend/e2e/**,**/*.test.ts,**/*.test.tsx"

titel "Bouwen en testen binnen de analyse"
dotnet build backend/Werfboek.slnx -c Release -warnaserror
"$WB_ROOT/scripts/test.sh" backend

titel "SonarScanner end (wacht op quality gate)"
dotnet tool run --tool-manifest backend/.config/dotnet-tools.json dotnet-sonarscanner end /d:sonar.token="$SONAR_TOKEN"
ok "Quality gate gehaald"
