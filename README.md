# Werfboek

Offertes, bonnen scannen, materiaal en uren per werf, en facturen, voor Belgische vakmensen.
React + TypeScript · C# / .NET 10 (onion) · PostgreSQL · Docker · Proxmox (OpenTofu) · GitHub Actions.

## Waar begin je?

| Wil je… | Lees |
|---|---|
| weten wat Werfboek doet | [docs/PLAN.md](docs/PLAN.md) |
| weten hoe het technisch werkt | [docs/ARCHITECTUUR.md](docs/ARCHITECTUUR.md) |
| alles van nul opzetten (Proxmox → productie) | [docs/AANPAK.md](docs/AANPAK.md) |
| weten hoe het eruitziet | [docs/DESIGN.md](docs/DESIGN.md) |
| Claude Code laten bouwen | [CLAUDE.md](CLAUDE.md) |

## Dagelijks gebruik

```bash
./scripts/dev.sh up            # alles lokaal starten → http://localhost:8080
./scripts/dev.sh web           # frontend met hot reload → http://localhost:5173
./scripts/dev.sh api           # backend met hot reload
./scripts/test.sh all          # alle tests
./scripts/gen-api.sh           # TypeScript-types uit de backend genereren
./scripts/release.sh minor     # nieuwe versie naar productie
```

## Scripts

| Script | Waar | Wat |
|---|---|---|
| `scripts/infra.sh` | Je pc | VM's op Proxmox aanmaken met OpenTofu (`deploy/tofu/`) |
| `scripts/server/bootstrap.sh` | Nieuwe VM | Docker, firewall, updates, gebruiker deploy, back-up-cron, Tailscale |
| `scripts/remote.sh` | CI / je pc | `deploy.sh` op een VM draaien via Tailscale SSH, of een tunnel openen |
| `scripts/scaffold.sh` | Je pc | Lege backend (onion) en frontend aanmaken (één keer) |
| `scripts/dev.sh` | Je pc | Lokaal ontwikkelen |
| `scripts/test.sh` | Je pc / CI | Unit, integratie, architectuur, frontend, e2e, scripts |
| `scripts/sonar.sh` | CI | SonarQube Cloud-analyse + quality gate |
| `scripts/build-images.sh` | CI | Docker-images bouwen, scannen (Trivy), pushen naar GHCR, hertaggen |
| `scripts/deploy.sh` | Test/prod-VM | Uitrollen met back-up, migratie, rooktest en automatisch terugrollen |
| `scripts/smoke-test.sh` | Overal | Snelle controle na een uitrol |
| `scripts/backup.sh` / `restore.sh` | Test/prod-VM | Back-up (ook buitenshuis) en herstel |
| `scripts/release.sh` | Je pc | Versietag maken → productie |
| `scripts/gen-api.sh` | Je pc / CI | API-types genereren of controleren |
