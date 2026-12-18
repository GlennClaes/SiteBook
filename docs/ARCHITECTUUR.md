# Werfboek – architectuur

Hoe Werfboek technisch in elkaar zit: de lagen, de tests, de kwaliteitscontrole, de omgevingen en de weg van een regel code tot in productie.

---

## 1. Overzicht

```
                         internet
                            │
     werfboek.be ───────────┼─────────── test.werfboek.be (alleen jij, via Cloudflare Access)
                            │
                     Cloudflare Tunnel        (géén open poorten in je router)
                            │
┌─────────────────────── Proxmox ─────────────────────┐      GitHub (gratis, publieke repo)
│                                                     │      ┌──────────────────────────┐
│  VM werfboek-prod            VM werfboek-test       │      │ Actions: bouwen, testen  │
│  ┌───────────────────┐       ┌───────────────────┐  │      │ GHCR: images             │
│  │ cloudflared       │       │ cloudflared       │  │      └────────────┬─────────────┘
│  │ web (Caddy+React) │       │ web               │  │                   │ Tailscale + SSH
│  │ api   (.NET)      │       │ api               │◄─┼───────────────────┘ (uitrol)
│  │ worker (.NET)     │       │ worker            │  │
│  │ postgres          │       │ postgres          │  │      SonarQube Cloud (quality gate)
│  └───────────────────┘       └───────────────────┘  │      UptimeRobot (monitoring)
│                                                     │
│  Proxmox Backup Server / vzdump → elke nacht        │
└─────────────────────────────────────────────────────┘
```

| VM | vCPU | RAM | Schijf | Doel |
|---|---|---|---|---|
| `werfboek-test` | 2 | 4 GB | 40 GB | Testomgeving, altijd de laatste versie van `main` |
| `werfboek-prod` | 4 | 8 GB | 100 GB | Productie, alleen getagde versies |

Beide: Debian 13, aangemaakt met **OpenTofu** (`deploy/tofu/`, via `scripts/infra.sh apply`) en ingericht met `scripts/server/bootstrap.sh`. Er is geen infra-VM: CI, registry, SonarQube en monitoring zijn gratis diensten buiten je server.

---

## 2. Onion-architectuur (backend)

```
            ┌───────────────────────────────────────────────┐
            │  Werfboek.Api  ·  Werfboek.Worker              │  ← buitenste schil: hosts
            │  ┌─────────────────────────────────────────┐  │
            │  │  Werfboek.Infrastructure                │  │  ← EF Core, QuestPDF, Claude,
            │  │  ┌───────────────────────────────────┐  │  │     mail, bestanden, Hangfire
            │  │  │  Werfboek.Application             │  │  │  ← use cases + interfaces
            │  │  │  ┌─────────────────────────────┐  │  │  │
            │  │  │  │  Werfboek.Domain            │  │  │  │  ← kern: entiteiten, regels
            │  │  │  └─────────────────────────────┘  │  │  │
            │  │  └───────────────────────────────────┘  │  │
            │  └─────────────────────────────────────────┘  │
            └───────────────────────────────────────────────┘
          Afhankelijkheden wijzen altijd naar binnen, nooit naar buiten.
```

### De lagen

| Project | Bevat | Mag afhangen van |
|---|---|---|
| **Werfboek.Domain** | Entiteiten (`Offerte`, `Factuur`, `Project`, `Bon`…), value objects (`Geld`, `BtwTarief`, `Factuurnummer`, `GestructureerdeMededeling`, `BtwNummer`), domeinregels ("een definitieve factuur is onveranderlijk"), domain events, domeinfouten | **Niets** (alleen de .NET-basisbibliotheek) |
| **Werfboek.Application** | Use cases (`MaakOfferte`, `AanvaardOfferte`, `ScanBon`, `MaakFactuurVanProject`…), DTO's, validatie (FluentValidation), **interfaces** voor alles van buiten: `IOfferteRepository`, `IUnitOfWork`, `IBonLezer`, `IPdfGenerator`, `IMailer`, `IBestandOpslag`, `IAchtergrondTaken`, `IKlok`, `ICurrentUser` | Domain |
| **Werfboek.Infrastructure** | Implementaties: `WerfboekDbContext` (EF Core + Npgsql), repositories, migraties, RLS-interceptor, `ClaudeBonLezer` (Anthropic SDK), `QuestPdfGenerator`, `SmtpMailer`, `SchijfOpslag`, Hangfire-taken | Application (en dus Domain) |
| **Werfboek.Api** | ASP.NET Core minimal APIs (endpoints per feature), Identity + cookies, autorisatiebeleid, OpenAPI, foutafhandeling (ProblemDetails), health checks, **composition root** (DI) | Application, Infrastructure (alleen voor registratie in DI) |
| **Werfboek.Worker** | Hangfire-server die de achtergrondtaken uitvoert | Application, Infrastructure |

### Regels die automatisch getest worden (`Werfboek.Architecture.Tests`, ArchUnitNET)
1. `Domain` verwijst naar geen enkel ander Werfboek-project en niet naar EF Core, ASP.NET of andere frameworks.
2. `Application` verwijst niet naar `Infrastructure`, `Api` of `Worker`, en niet naar EF Core.
3. `Infrastructure` verwijst niet naar `Api` of `Worker`.
4. Endpoints in `Api` gebruiken nooit rechtstreeks de `DbContext`, alleen use cases.
5. Klassen die eindigen op `Repository` staan in `Infrastructure` en implementeren een interface uit `Application`.
6. Entiteiten in `Domain` hebben geen publieke setters (wijzigen gaat via methodes met regels).

Breekt iemand (ook Claude Code) een regel, dan faalt de build.

### Bewuste keuzes
- **Geen MediatR en geen AutoMapper.** Beide zijn sinds 2025 commercieel geworden. Use cases zijn gewone klassen met een `Handle`-methode die via DI geïnjecteerd worden. Mappen gebeurt met de hand (expliciet en makkelijk te testen).
- **Result-patroon** voor verwachte fouten (`Result<T>` met een `Fout`), uitzonderingen alleen voor echte fouten.
- **Geld** is een value object met `long Centen`. Nooit `decimal` of `double` door elkaar.
- **Tijd** via `IKlok` (of `TimeProvider` van .NET), zodat tests met een vaste datum kunnen werken (vervaldatums, geldigheid van offertes).
- **Feature-mappen** in Application en Api (`Offertes/`, `Facturen/`, `Scans/`…) in plaats van mappen per soort (`Services/`, `Controllers/`).

### Multi-tenant (bedrijven gescheiden)
1. `ICurrentUser` levert `OrganisatieId` uit de sessiecookie.
2. **EF Core global query filter** op elke entiteit die `IOrganisatieEigendom` implementeert.
3. Bij het opslaan zet een `SaveChanges`-interceptor `OrganisatieId` automatisch, en weigert een wijziging aan een rij van een ander bedrijf.
4. **PostgreSQL row-level security**: een connection-interceptor zet `SET app.organisatie_id = …` per verzoek; de RLS-policy laat alleen die rijen toe. De applicatie verbindt met een gebruiker **zonder** `BYPASSRLS`.
5. Integratietests bewijzen voor **elk** endpoint dat bedrijf A niets van bedrijf B kan lezen of wijzigen.

### Database-migraties
- EF Core-migraties, gebundeld als **migration bundle** (`efbundle`) in een aparte container `migrate`.
- Bij een uitrol draait `migrate` **vóór** de nieuwe api start. Faalt de migratie, dan blijft de oude versie draaien.
- **Expand/contract:** een migratie moet ook met de vorige versie van de code werken (eerst kolom toevoegen, later pas oude kolom verwijderen). Zo kan je altijd terugrollen.

### Solution-structuur
```
backend/
├─ Werfboek.slnx
├─ global.json                   (vaste .NET 10 SDK-versie)
├─ Directory.Build.props         (nullable, warnings as errors, analyzers voor alle projecten)
├─ Directory.Packages.props      (alle pakketversies op één plaats)
├─ .editorconfig
├─ src/
│  ├─ Werfboek.Domain/
│  ├─ Werfboek.Application/
│  ├─ Werfboek.Infrastructure/
│  ├─ Werfboek.Api/
│  └─ Werfboek.Worker/
└─ tests/
   ├─ Werfboek.Domain.Tests/           unit
   ├─ Werfboek.Application.Tests/      unit (met fakes)
   ├─ Werfboek.Infrastructure.Tests/   integratie (Testcontainers + PostgreSQL)
   ├─ Werfboek.Api.Tests/              integratie (WebApplicationFactory + Testcontainers)
   └─ Werfboek.Architecture.Tests/     architectuurregels (ArchUnitNET)
```

### Belangrijkste pakketten
| Doel | Pakket |
|---|---|
| Database | `Npgsql.EntityFrameworkCore.PostgreSQL`, `Microsoft.EntityFrameworkCore.Design` |
| Inloggen | `Microsoft.AspNetCore.Identity.EntityFrameworkCore` |
| Achtergrondtaken | `Hangfire.AspNetCore`, `Hangfire.PostgreSql` |
| PDF | `QuestPDF` (gratis onder 1 miljoen dollar omzet; daarboven betalend) |
| Claude | `Anthropic` (officiële SDK) |
| Afbeeldingen | `SixLabors.ImageSharp` (let op de licentievoorwaarden) of `SkiaSharp` |
| Validatie | `FluentValidation` |
| Logging | `Serilog.AspNetCore` (JSON naar de console) |
| API-beschrijving | `Microsoft.AspNetCore.OpenApi` + Scalar als documentatiepagina |
| Mail | `MailKit` |
| Tests | `xunit.v3`, `Shouldly`, `NSubstitute`, `Testcontainers.PostgreSql`, `Microsoft.AspNetCore.Mvc.Testing`, `TngTech.ArchUnitNET.xUnitV3`, `coverlet.collector`, `Bogus` (testdata) |

---

## 3. Frontend

```
frontend/
├─ src/
│  ├─ app/            router, providers, layout (onderbalk / zijbalk)
│  ├─ features/       offertes/, projecten/, scan/, uren/, facturen/, klanten/, instellingen/
│  │                  (elk met eigen components, hooks, queries, routes)
│  ├─ components/ui/  shadcn/ui-componenten in Werfboek-stijl
│  ├─ lib/api/        gegenereerde types + client uit de OpenAPI van de backend
│  ├─ lib/            geld- en datumopmaak, offline wachtrij (IndexedDB)
│  └─ styles/         Tailwind + designtokens uit DESIGN.md
├─ e2e/               Playwright-tests
└─ public/            icoon, manifest
```

| Doel | Keuze |
|---|---|
| Bouwen | Vite |
| Routing | TanStack Router (type-veilige routes) |
| Gegevens ophalen | TanStack Query (cache, opnieuw proberen, optimistic updates) |
| API-client | `openapi-typescript` + `openapi-fetch`: types worden **gegenereerd** uit de backend. `scripts/gen-api.sh` |
| Formulieren | React Hook Form + Zod (alleen voor invoer in de browser; de echte validatie gebeurt in de backend) |
| Stijl | Tailwind CSS + shadcn/ui, aangepast volgens DESIGN.md |
| Animatie | Motion |
| PWA | `vite-plugin-pwa` (installeerbaar, offline scannen) |
| Testen | Vitest + Testing Library + MSW (nep-API), Playwright (e2e) |
| Kwaliteit | ESLint (strict), Prettier, TypeScript `strict` |

De frontend wordt **statisch gebouwd** en geserveerd door Caddy in het `web`-image. Caddy stuurt `/api/*` door naar de api. Zo zitten frontend en API op hetzelfde domein, en werkt de beveiligde cookie zonder CORS-gedoe.

---

## 4. Testpiramide

```
              ┌──────────┐
              │   E2E    │  Playwright: ±20 belangrijkste stromen (offerte → aanvaard → factuur)
              ├──────────┤
            ┌─┴──────────┴─┐
            │  Integratie   │  API + echte PostgreSQL (Testcontainers), isolatie van bedrijven
            ├───────────────┤
        ┌───┴───────────────┴───┐
        │        Unit            │  Domein + use cases + React-componenten: snel, veel
        └────────────────────────┘
        + Architectuurtests (ArchUnitNET) + statische analyse (SonarQube, analyzers, ESLint)
```

| Soort | Waar | Wat zeker getest wordt | Draait |
|---|---|---|---|
| **Unit – domein** | `Werfboek.Domain.Tests` | Geld en afronding, btw per tarief, marges, nummering, gestructureerde mededeling (modulo 97), offerte-opties, statusovergangen | Elke build, < 5 s |
| **Unit – use cases** | `Werfboek.Application.Tests` | Elke use case met fakes: rechten per rol, validatie, foutpaden | Elke build |
| **Integratie – data** | `Werfboek.Infrastructure.Tests` | Migraties, repositories, RLS, Hangfire-taken, PDF wordt gemaakt | Elke PR (Docker nodig) |
| **Integratie – API** | `Werfboek.Api.Tests` | Elk endpoint: 200/400/401/403/404, **bedrijf A ziet niets van B**, cookies, rate limits | Elke PR |
| **Architectuur** | `Werfboek.Architecture.Tests` | Onion-regels (§2) | Elke build |
| **Unit – frontend** | `frontend/src/**/*.test.tsx` | Componenten, opmaak van bedragen, offline wachtrij | Elke build |
| **E2E** | `frontend/e2e` | Inloggen, offerte maken en aanvaarden, bon scannen (Claude gemockt), factuur maken | Elke PR (tegen een volledige Docker-stack) en na elke uitrol op test (rooktest) |

**Claude in tests:** de `IBonLezer` wordt in tests vervangen door een fake met vaste antwoorden. Een aparte, handmatig te starten test (`[Trait("Categorie","Live")]`) stuurt echte voorbeeldbonnen naar de Claude API om de herkenning te controleren.

**Dekking:** het doel is ≥ 80% op `Domain` en `Application`. Op `Api`/`Infrastructure` tellen de integratietests. Dekking op zich is geen doel; elke **regel met geld of rechten** moet een test hebben.

---

## 5. Kwaliteit: SonarQube Cloud

- **SonarQube Cloud** (sonarcloud.io), gratis voor publieke repositories. Niets te onderhouden op je eigen server.
- Eén Sonar-project met backend (C#) en frontend (TypeScript), plus dekking: OpenCover van coverlet voor C# en `lcov` van Vitest voor TypeScript.
- **Quality gate** (standaard "Sonar way"): geen nieuwe bugs of kwetsbaarheden, dekking op nieuwe code ≥ 80%, duplicatie ≤ 3%. Faalt de gate, dan faalt de pipeline en gaat er niets naar test.
- Sonar draait bij **elke pull request** (met commentaar in de PR) en bij elke push op `main`. Pull requests uit forks krijgen geen secrets en slaan Sonar over.
- "Automatic Analysis" staat uit in SonarQube Cloud: de analyse gebeurt in CI (`scripts/sonar.sh`), zodat de dekking meekomt.

---

## 6. Omgevingen

| | **dev** | **test** | **prod** |
|---|---|---|---|
| Waar | Je eigen pc | VM `werfboek-test` | VM `werfboek-prod` |
| Adres | `http://localhost:8080` | `https://test.werfboek.be` | `https://werfboek.be` |
| Wie | Jij | Jij (Cloudflare Access: alleen jouw e-mail) | Alle klanten |
| Welke versie | Je huidige code | Automatisch: elke geslaagde commit op `main` | Alleen getagde versies `vX.Y.Z` |
| Gegevens | Demo-gegevens (`--seed`) | Demo-gegevens, **nooit** echte klantgegevens | Echt |
| Claude API | Fake of eigen sleutel | Echte sleutel met laag maandlimiet | Echte sleutel |
| Mail | Mailpit (vangt alle mails op) | Mailpit of een testinbox | Echte SMTP-provider |
| Peppol | Uit | Sandbox van de provider | Productie |
| Configuratie | `deploy/env/dev.env` | `/opt/werfboek/.env` op de VM | `/opt/werfboek/.env` op de VM |

Eén `deploy/compose.yml` voor alle omgevingen. Alleen de `.env` en de image-tag verschillen. **Hetzelfde image** dat op test getest werd, gaat naar productie; er wordt niets opnieuw gebouwd.

---

## 7. CI/CD

### Branches en versies
- `main` is altijd uitrolbaar. Werk gebeurt op branches (`feature/offerte-opties`) via een pull request.
- Bescherm `main` in GitHub: merge alleen als CI groen is.
- Een release is een git-tag `vMAJOR.MINOR.PATCH` (bv. `v1.4.0`), gemaakt met `scripts/release.sh`.

### Pipelines (`.github/workflows/`)

```
Pull request ──► pipeline.yml
                  ├─ backend: restore → build (warnings as errors) → unit + architectuur
                  │           → integratie (Testcontainers) → dekking
                  ├─ frontend: lint → typecheck → unit (Vitest) → build
                  ├─ e2e: volledige stack in Docker → Playwright
                  ├─ sonar: SonarQube Cloud quality gate
                  └─ shellcheck op alle scripts

Push op main ──► pipeline.yml (zelfde) ──► images bouwen
                 ──► Trivy-scan ──► push naar GHCR (tag = commit-sha)
                 ──► Tailscale ──► remote.sh: deploy.sh test <sha> op de test-VM
                 ──► SSH-tunnel ──► Playwright-smoke tegen test

Tag v1.4.0 ────► release.yml: hertag <sha> → v1.4.0 in GHCR
                 ──► Tailscale ──► remote.sh: deploy.sh prod v1.4.0 op de prod-VM
                     (back-up → migratie → start → health → rooktest → bij fout: terugrollen)
```

### Waar draait wat?
- **Alles** draait op **GitHub-runners** (`ubuntu-latest`). Voor een publieke repository zijn die minuten gratis en onbeperkt. Geen eigen runners om te onderhouden.
- **Uitrol:** de job sluit tijdelijk aan op je Tailscale-netwerk (tag `tag:ci`, kortlevende sleutel via een OAuth-client) en draait via Tailscale SSH `scripts/remote.sh`. Dat zet de repo op de VM op de juiste commit en start `deploy.sh`. Er hoeft geen poort open in je router.
- **Beveiliging:** pull requests (ook uit forks) draaien op GitHub-runners zonder secrets, en kunnen dus nooit bij je server. Alleen jobs op `main`, op tags en de handmatige rollback krijgen de Tailscale-secrets. De Tailscale-ACL laat `tag:ci` alleen als gebruiker `deploy` binnen op `tag:werfboek`.

### Goedkeuring voor productie
"Required reviewers" voor een omgeving zijn op GitHub voor privé-repositories alleen beschikbaar met GitHub Enterprise. Daarom is de goedkeuring hier **het zetten van de tag zelf**: alleen jij kan een tag pushen, en `release.sh` controleert eerst of die commit groen op test staat.

### Image-registry
**GitHub Container Registry** (`ghcr.io/glennclaes/werfboek-*`). De packages staan publiek, zoals de code, dus test en prod hoeven niet in te loggen om images op te halen. Er staan geen geheimen in de images: die komen uit `/opt/werfboek/.env`.

---

## 8. Uitrollen en terugrollen (`scripts/deploy.sh`)

Op de doel-VM, gestart door `scripts/remote.sh` vanuit GitHub Actions (of met de hand):

```
deploy.sh <test|prod> <versie>
 1. lock nemen (nooit twee uitrollen tegelijk)
 2. images van <versie> ophalen uit de registry
 3. prod: database-back-up (pg_dump) → /opt/werfboek/backups/pre-deploy-<versie>.dump
 4. migrate-container met <versie> draaien    ── faalt? → stop, oude versie draait gewoon door
 5. api, worker en web starten met <versie>
 6. wachten tot /health/ready OK is (max. 120 s)
 7. rooktest (scripts/smoke-test.sh)
 8. alles OK → <versie> wordt "huidige", de vorige wordt "vorige"
    fout      → automatisch terug naar "vorige" + foutcode, zodat de pipeline rood wordt
```

Met de hand terugrollen: `./scripts/deploy.sh prod --rollback`.

Omdat migraties *expand/contract* volgen (§2), werkt de vorige versie nog met de nieuwe database. Kan dat uitzonderlijk niet, dan herstel je de back-up van stap 3 met `scripts/restore.sh`.

---

## 9. Beveiliging

- **Geen open poorten**: alles via Cloudflare Tunnel; beheer via Tailscale.
- **Firewall (ufw)** op elke VM: alleen SSH vanaf je thuisnetwerk of Tailscale.
- **Automatische beveiligingsupdates** van Debian (`unattended-upgrades`).
- **Geheimen** alleen in `/opt/werfboek/.env` (rechten 600) en als GitHub Secrets; nooit in Git.
- **Trivy** scant elk image op bekende kwetsbaarheden; bij een kritieke kwetsbaarheid stopt de pipeline.
- **Dependabot** maakt wekelijks pull requests voor nieuwe versies van pakketten, Docker-images en GitHub Actions. Die gaan door dezelfde CI.
- **API:** rate limiting (inloggen, scannen, publieke offertelinks), antiforgery bij cookies, ProblemDetails zonder interne details, security-headers in Caddy.
- **Database:** de app gebruikt een gebruiker zonder `BYPASSRLS` en zonder rechten om tabellen te wijzigen; migraties draaien met een aparte gebruiker.

---

## 10. Monitoring en logs

- **Health checks**: `/health/live` (proces draait) en `/health/ready` (database en schijf bereikbaar).
- **UptimeRobot** (gratis plan) controleert elke 5 minuten `/api/health/ready` van prod en stuurt een melding (e-mail of app). Het draait buiten je huis, dus je krijgt ook een melding als je internet of stroom uitvalt.
- **Logs**: Serilog schrijft JSON naar de console; `docker compose logs` of later centraal in Grafana Loki of Seq.
- **Hangfire-dashboard** op `/beheer/taken`, alleen voor de platformbeheerder.
