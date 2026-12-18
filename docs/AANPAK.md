# Werfboek – aanpak: van lege Proxmox-server tot productie

Een stappenplan, in volgorde. Elke stap zegt **waar** je het doet en **welk script** het werk doet. Reken op een (lange) namiddag voor stap 1 tot 7. Daarna bouw je de app fase per fase met Claude Code.

Voorbeeld-IP-adressen (pas aan in `deploy/tofu/main.tf` → `vms`):

| VM | ID | IP |
|---|---|---|
| werfboek-test | 120 | 192.168.1.120 |
| werfboek-prod | 130 | 192.168.1.130 |

Wat het kost: **niets**, buiten je domein en stroom. GitHub Actions, GHCR, SonarQube Cloud, Tailscale en UptimeRobot zijn gratis voor een publieke repository en dit gebruik.

---

## Stap 0 – Wat je nodig hebt

- [ ] Proxmox VE met minstens 6 cores en 16 GB RAM vrij (test 4 GB, prod 8 GB, plus marge)
- [ ] Een **publieke** repository op GitHub (bv. `jouwnaam/werfboek`). Geheimen staan nooit in Git, alleen in `/opt/werfboek/.env` en in GitHub Secrets.
- [ ] Een domein (bv. `werfboek.be`) in een gratis **Cloudflare**-account
- [ ] Gratis accounts bij **Tailscale**, **SonarQube Cloud** (inloggen met GitHub) en **UptimeRobot**
- [ ] Op je eigen pc: Git, Docker Desktop (of Docker Engine), .NET 10 SDK, Node.js 22, de GitHub CLI (`gh`), **OpenTofu** (`tofu`), Claude Code
- [ ] Een SSH-sleutel (`ssh-keygen -t ed25519`), waarvan je de publieke sleutel naar de Proxmox-host kopieert (`ssh-copy-id root@proxmox`) en in je ssh-agent laadt
- [ ] Liefst een UPS voor de server

---

## Stap 1 – Repository vullen (je pc)

```bash
git clone git@github.com:jouwnaam/werfboek.git && cd werfboek
# kopieer alle bestanden uit dit pakket in de map
chmod +x scripts/*.sh scripts/*/*.sh deploy/postgres/init.sh
./scripts/scaffold.sh             # maakt backend/ (onion) en frontend/ aan en bouwt ze
./scripts/test.sh frontend        # controle
git add . && git commit -m "Werfboek: basis" && git push
```

In GitHub:
- **Settings → Branches**: bescherm `main` (pull request verplicht, status checks van de pipeline verplicht).
- **Settings → Actions → General**: "Require approval for all outside collaborators" voor workflows uit forks.

---

## Stap 2 – VM's aanmaken met OpenTofu (je pc)

1. Proxmox → **Datacenter → Permissions → API Tokens → Add**: gebruiker `root@pam`, token-ID `tofu`, *Privilege Separation* uit. Kopieer het token.
2. Op je pc:

```bash
cp deploy/tofu/terraform.tfvars.example deploy/tofu/terraform.tfvars   # staat in .gitignore
nano deploy/tofu/terraform.tfvars                                      # Proxmox-URL en token
./scripts/infra.sh plan
./scripts/infra.sh apply
```

De state (`deploy/tofu/terraform.tfstate`) staat alleen op je pc. Zet er een kopie van bij je back-ups. Een VM groter maken: pas `vms` aan in `main.tf` en draai opnieuw `apply`.

Zet in Proxmox meteen een **back-uptaak**: Datacenter → Backup → Add → elke nacht, selectie op tag `werfboek`, naar je Proxmox Backup Server of een aparte schijf.

---

## Stap 3 – VM's inrichten (op elke VM)

```bash
# vanaf je pc, voor elke VM:
scp -r scripts beheer@192.168.1.120:~/
ssh beheer@192.168.1.120 'sudo ~/scripts/server/bootstrap.sh --rol test'

scp -r scripts beheer@192.168.1.130:~/
ssh beheer@192.168.1.130 'sudo ~/scripts/server/bootstrap.sh --rol prod'
```

Daarna op elke VM: `sudo tailscale up --ssh --advertise-tags=tag:werfboek` en log in via de link.

---

## Stap 4 – Tailscale: GitHub Actions mag uitrollen

1. Tailscale-beheer → **Access controls**. Voeg toe (naast wat er al staat):

```json
"tagOwners": {
  "tag:werfboek": ["autogroup:admin"],
  "tag:ci":       ["autogroup:admin"]
},
"grants": [
  { "src": ["tag:ci"], "dst": ["tag:werfboek"], "ip": ["22"] }
],
"ssh": [
  { "action": "accept", "src": ["tag:ci"], "dst": ["tag:werfboek"], "users": ["deploy"] }
]
```

2. **Settings → OAuth clients → Generate**: scope *Auth Keys* (write), tag `tag:ci`.
3. In GitHub → Settings → Secrets and variables → Actions:
   - **Secret** `TS_OAUTH_CLIENT_ID` en **Secret** `TS_OAUTH_SECRET`

Controle vanaf je pc (ook in je tailnet): `./scripts/remote.sh werfboek-test deploy $(git rev-parse HEAD) test --status`.

---

## Stap 5 – SonarQube Cloud, GHCR en monitoring

1. **SonarQube Cloud** (sonarcloud.io) → inloggen met GitHub → organisatie importeren → project `werfboek` analyseren.
   - **Administration → Analysis Method**: zet **Automatic Analysis uit** (we analyseren in CI, met dekking).
   - **My Account → Security**: genereer een token.
2. In GitHub → Settings → Secrets and variables → Actions:
   - **Secret** `SONAR_TOKEN` = dat token
   - **Variable** `SONAR_ORGANIZATION` = je organisatiesleutel in SonarQube Cloud
   - **Variable** `SONAR_PROJECT_KEY` = de projectsleutel (bv. `glennclaes_werfboek`)
3. **GHCR**: na de eerste push op `main` staan er vier packages (`werfboek-api`, `-worker`, `-migrate`, `-web`) onder je GitHub-profiel → Packages. Zet elk op **Public** (Package settings → Change visibility), zodat test en prod ze zonder login kunnen ophalen.
4. **UptimeRobot**: monitor (HTTP, 5 min) op `https://werfboek.be/api/health/ready`, melding naar e-mail of de app. Test staat achter Cloudflare Access en controleert de pipeline zelf al.

---

## Stap 6 – Cloudflare: domein en tunnels

1. Cloudflare → **Zero Trust → Networks → Tunnels** → maak twee tunnels: `werfboek-prod` en `werfboek-test`. Kopieer van elk het token.
2. Bij elke tunnel een **Public hostname**:
   - `werfboek.be` → Service `http://web:80` (prod-tunnel)
   - `test.werfboek.be` → Service `http://web:80` (test-tunnel)
3. **Zero Trust → Access → Applications**: maak een applicatie voor `test.werfboek.be` met een policy "Allow → e-mail = jouw adres". Zo kan alleen jij de testomgeving zien.
4. SSL/TLS-modus: **Full**.

---

## Stap 7 – Configuratie op test en prod

```bash
ssh beheer@192.168.1.120
sudo -iu deploy
cp ~/scripts/../deploy/env/server.env.example /opt/werfboek/.env   # of kopieer het vanaf je pc
nano /opt/werfboek/.env      # WERFBOEK_OMGEVING=test, PUBLIC_URL=https://test.werfboek.be, wachtwoorden, tunneltoken, ...
chmod 600 /opt/werfboek/.env
```

Idem op prod met `WERFBOEK_OMGEVING=prod` en `PUBLIC_URL=https://werfboek.be`. Gebruik **andere** wachtwoorden en een **andere** Claude-API-sleutel voor test en prod.

---

## Stap 8 – Eerste uitrol

1. Maak een kleine wijziging op een branch, open een pull request → de pipeline draait alle tests.
2. Merge naar `main` → tests + SonarQube Cloud + images + **automatisch naar test**. Volg het in GitHub → Actions.
3. Controleer `https://test.werfboek.be`.
4. Op je pc: `./scripts/release.sh minor` → tag `v0.1.0` → **productie**.
5. Controleer `https://werfboek.be`.

Lukt er iets niet? Elke stap in GitHub Actions toont de uitvoer van het script; voer hetzelfde script met de hand uit (`./scripts/remote.sh …` vanaf je pc, of `deploy.sh` op de VM) om het te debuggen.

---

## Stap 9 – De app bouwen met Claude Code

Vanaf nu werk je fase per fase volgens `docs/PLAN.md` §9:

```
Lees CLAUDE.md en docs/. Start fase 1 (Identity, bedrijven, rollen, multi-tenant).
Maak een branch, eerst een plan, wacht op mijn akkoord.
```

Elke fase: branch → Claude Code bouwt met tests → `./scripts/test.sh all` → pull request → pipeline groen → merge → automatisch op test → zelf testen op je gsm → `./scripts/release.sh minor` → productie.

---

## Onderhoud – wat, wanneer, met welk script

| Wanneer | Wat | Hoe |
|---|---|---|
| Elke nacht (automatisch) | Database + bestanden back-uppen | cron → `backup.sh --offsite` |
| Elke nacht (automatisch) | Back-up van alle VM's | Proxmox-back-uptaak |
| Elke week (automatisch) | Pull requests met updates | Dependabot → pipeline |
| Elke week | Updates nalopen en mergen | GitHub |
| Elke maand | **Herstel oefenen** op test | `restore.sh` met een back-up van test |
| Bij elke wijziging aan de VM's | Proxmox-VM's bijwerken | `./scripts/infra.sh plan` → `apply` (en back-up van de state) |
| Bij een probleem in prod | Terug naar vorige versie | GitHub → Actions → rollback → prod (werkt ook op je gsm) |
| Bij een groot probleem | Database terugzetten | `restore.sh` op prod (met de pre-deploy-back-up) |
