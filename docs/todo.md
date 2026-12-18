De pipeline draait nu volledig op gratis GitHub-runners, zonder eigen runners en zonder infra-VM. De VM's maak je aan met OpenTofu. Shellcheck, actionlint en tofu validate zijn groen. Tegen je echte Proxmox, Tailscale en SonarQube Cloud heb ik nog niets gedraaid; dat gebeurt pas bij je eerste apply en de eerste push op main.

Wat er veranderd is (op branch ci/github-hosted-opentofu)
- Runners: alle jobs draaien op ubuntu-latest. Bij een publieke repo zijn die minuten gratis.
- Uitrollen zonder runner op de VM: het nieuwe scripts/remote.sh gaat via Tailscale SSH naar de VM, zet daar de repo op de juiste commit en start het bestaande deploy.sh. De rooktests op test lopen via een SSH-tunnel. Er gaat geen poort open in je router.
- Images: die staan nu in GHCR (GitHub Container Registry) in plaats van je eigen registry.
- SonarQube Cloud: gratis, en het draait nu ook op pull requests. Dat kon de Community Build niet. PR's uit forks en van Dependabot krijgen geen secrets en slaan Sonar over.
- OpenTofu: deploy/tofu/main.tf met de bpg/proxmox-provider (0.126) vervangt create-vm.sh. Je start het met ./scripts/infra.sh plan|apply. De state blijft lokaal en staat in .gitignore. Dependabot houdt de provider bij.
- Weg: de infra-VM, install-runner.sh, create-vm.sh, compose.infra.yml, de eigen SonarQube, de eigen registry en Uptime Kuma. Voor monitoring gebruik je UptimeRobot (gratis). Dat draait buiten je huis, dus je krijgt ook een melding als je internet of stroom uitvalt.
- Shellcheck: op ubuntu-latest is shellcheck geïnstalleerd, dus test.sh scripts zou op bestaande waarschuwingen gefaald hebben. cp -r is nu cp -R. SC2164 staat uit in .shellcheckrc, omdat set -e een mislukte cd al opvangt.
- Docs: AANPAK (stappen 0–5 herschreven), ARCHITECTUUR, PLAN en README zijn bijgewerkt.
- graphify: de graph staat in graphify-out/, met graphify update . (geen LLM, dus gratis). Die map staat in .gitignore. Het .tf-bestand komt pas in de graph na pip install "graphifyy[terraform]".

Wat je zelf nog moet doen (staat in AANPAK stap 2, 4 en 5)
1. Een API-token in Proxmox aanmaken en in deploy/tofu/terraform.tfvars zetten.
2. In Tailscale de ACL (tag:ci → tag:werfboek, gebruiker deploy) en een OAuth-client instellen. Daarna in GitHub de secrets TS_OAUTH_CLIENT_ID en TS_OAUTH_SECRET.
3. In SonarQube Cloud "Automatic Analysis" uitzetten. In GitHub SONAR_TOKEN als secret zetten, en SONAR_ORGANIZATION en SONAR_PROJECT_KEY als variabelen.
4. Na de eerste push de vier GHCR-packages op Public zetten, zodat de VM's ze zonder login kunnen ophalen.

Nog open
- gh vond de repo GlennClaes/SiteBook niet. Maak hem aan als publieke repo, of log in met het juiste account.
- Ik heb niets gecommit. Behalve README.md stond het hele project nog als untracked in git, en CLAUDE.md vraagt kleine commits. Zal ik het opsplitsen in een basiscommit plus deze wijziging, en een PR openen?
