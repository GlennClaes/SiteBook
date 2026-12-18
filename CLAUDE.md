# CLAUDE.md – instructies voor Claude Code in het Werfboek-project

Lees bij elke sessie eerst:
- `docs/PLAN.md` – wat Werfboek doet en in welke fase we zitten
- `docs/ARCHITECTUUR.md` – lagen, tests, omgevingen, CI/CD
- `docs/DESIGN.md` – hoe het eruitziet

## Stack (niet wijzigen zonder te vragen)
- **Backend:** C# · .NET 10 (LTS) · ASP.NET Core minimal APIs · EF Core + Npgsql (PostgreSQL 17) · ASP.NET Core Identity (cookies) · Hangfire (+PostgreSql) · QuestPDF · Anthropic (officiële C#-SDK) · FluentValidation · Serilog · MailKit
- **Frontend:** React 19 + TypeScript (strict, 5.9) · Vite · TanStack Router + Query · openapi-fetch (gegenereerde types) · React Hook Form + Zod · Tailwind + shadcn/ui · Motion · vite-plugin-pwa
- **Tests:** xUnit v3 · Shouldly · NSubstitute · Bogus · Testcontainers · WebApplicationFactory · ArchUnitNET · Vitest + Testing Library + MSW · Playwright
- **Niet gebruiken:** MediatR, AutoMapper (commercieel), EF Core InMemory-provider in tests (verbergt echte fouten), `decimal`/`double` voor geld.

## Onion-architectuur – harde regels
- `Werfboek.Domain` hangt van niets af. Geen EF Core-attributen, geen ASP.NET.
- `Werfboek.Application` hangt alleen van Domain af. Interfaces voor alles van buiten (repositories, `IBonLezer`, `IPdfGenerator`, `IMailer`, `IBestandOpslag`, `IAchtergrondTaken`, `ICurrentUser`, `TimeProvider`).
- `Werfboek.Infrastructure` implementeert die interfaces. EF-configuratie met `IEntityTypeConfiguration<T>`, niet met attributen.
- `Werfboek.Api` en `Werfboek.Worker` zijn hosts: alleen endpoints, DI-registratie en configuratie. Endpoints roepen use cases aan, nooit de `DbContext`.
- Organiseer per feature (`Offertes/`, `Facturen/`, …), niet per soort.
- Elke regel uit ARCHITECTUUR.md §2 staat als test in `Werfboek.Architecture.Tests`. Breek je er een, pas dan de code aan, niet de test.

## Domein
- Geld = value object `Geld` (`long Centen`). Btw per tarief afronden op de factuur.
- Entiteiten: geen publieke setters; wijzigen via methodes die regels afdwingen. Verwachte fouten via `Result<T>`.
- Nummering van offertes en facturen: doorlopend per organisatie, zonder gaten, in één transactie. Definitieve factuur = onveranderlijk; corrigeren = creditnota. Offerte wijzigen = nieuwe versie.
- Wettelijke teksten (6%, btw verlegd, voorwaarden) uit de instellingen per organisatie. **Verzin geen wetteksten**; vraag het.

## Multi-tenant en beveiliging
- Elke entiteit met bedrijfsgegevens implementeert `IOrganisatieEigendom`. Global query filter + SaveChanges-interceptor + PostgreSQL RLS (ARCHITECTUUR.md §2).
- De app verbindt als `werfboek_app` (geen BYPASSRLS). Migraties als `werfboek_migrator`.
- Voor **elk** nieuw endpoint een integratietest: 401 zonder login, 403 met verkeerde rol, en **bedrijf A kan niets van bedrijf B lezen of wijzigen**.
- Medewerkers krijgen nooit verkoopprijzen, marges of winst in een antwoord.
- Rate limiting op inloggen, scannen en publieke offertelinks.

## Database
- Elke wijziging = een EF Core-migratie (`dotnet ef migrations add <Naam> --project src/Werfboek.Infrastructure --startup-project src/Werfboek.Api`).
- **Expand/contract**: een migratie moet ook werken met de vorige versie van de code (eerst toevoegen, pas in een latere release verwijderen of hernoemen). Anders kan terugrollen niet.
- Tabel- en kolomnamen in `snake_case` (EFCore.NamingConventions).

## API-contract
- Alle routes onder `/api`. OpenAPI op `/api/openapi/v1.json`.
- Verplichte endpoints: `/api/health/live`, `/api/health/ready`, `/api/version` → `{ "versie": "...", "commit": "..." }` (uit de omgevingsvariabelen `WERFBOEK_VERSIE` en `WERFBOEK_COMMIT`).
- Fouten als ProblemDetails, zonder interne details.
- Na een wijziging aan de API: `./scripts/gen-api.sh` en commit de nieuwe types. CI controleert dit.

## Tests – wanneer is iets "klaar"?
- Domeinregel → eerst een unit-test in `Werfboek.Domain.Tests`, dan de code.
- Use case → unit-test met fakes in `Werfboek.Application.Tests`.
- Endpoint → integratietest in `Werfboek.Api.Tests` (Testcontainers, echte PostgreSQL).
- Belangrijke gebruikersstroom → Playwright-test in `frontend/e2e`. Snelle, kritieke tests krijgen de tag `@smoke` (die draaien ook na elke uitrol op test).
- Claude-aanroepen zijn in tests altijd gefaked. Echte aanroepen alleen in tests met `[Trait("Categorie","Live")]`, die standaard niet draaien.
- Klaar = `./scripts/test.sh all` is groen en `docker compose` start met `./scripts/dev.sh up`.

## Scripts en infrastructuur
- Alles wat herhaald wordt, komt in een script in `scripts/` (bash, `set -Eeuo pipefail`, `source scripts/lib/common.sh`, Nederlandstalige meldingen). Geen losse commando's in de documentatie die niet ook in een script zitten.
- Workflows in `.github/workflows/` roepen alleen scripts aan, zodat alles lokaal net zo werkt als in CI.
- Wijzig `deploy/compose.yml` zo dat het voor test en prod gelijk blijft; verschillen alleen via `.env`.
- Nieuwe omgevingsvariabele → toevoegen aan `deploy/compose.yml`, `deploy/env/dev.env` en `deploy/env/server.env.example`.

## Fase 0 – extra taken
- Zet Central Package Management op (`backend/Directory.Packages.props`, `ManagePackageVersionsCentrally`) en haal de versies uit de csproj-bestanden. Activeer daarna de COPY-regel in `deploy/docker/backend.Dockerfile`.
- Voeg `EFCore.NamingConventions` toe.
- Configureer shadcn/ui (`npx shadcn@latest init`) en TanStack Router (file-based routes) in de frontend.

## Werkwijze
- Werk per fase uit `docs/PLAN.md` §9. Eerst een plan, wachten op akkoord.
- Branch per onderwerp, kleine commits, pull request. Merge pas als de pipeline groen is.
- Interface-teksten in het Vlaams-Nederlands volgens DESIGN.md §9. Code, namen in code en commits mogen Engels of Nederlands, maar consequent per laag (domeinbegrippen in het Nederlands: `Offerte`, `Factuur`, `Werf`).
- Mobiel eerst: elk scherm controleren op 375px, aanraakdoelen ≥ 48px, invoer ≥ 16px.
