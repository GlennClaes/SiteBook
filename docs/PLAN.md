# Werfboek – projectplan (versie 3)

> Offertes, bonnen scannen, materiaal en uren per werf, en facturen.
> **React + TypeScript** frontend, **C# / .NET 10** backend in **onion-architectuur**, volledig getest, met **SonarQube**, **CI/CD** en een **test-** en **productieomgeving** op je Proxmox-server. Alles geautomatiseerd met shellscripts.

December 2026

Dit plan beschrijft **wat** Werfboek doet. Hoe het technisch in elkaar zit, staat in [ARCHITECTUUR.md](ARCHITECTUUR.md). Hoe je het stap voor stap uitrolt, staat in [AANPAK.md](AANPAK.md). Hoe het eruitziet, staat in [DESIGN.md](DESIGN.md).

---

## 1. In het kort

| | |
|---|---|
| **Frontend** | React 19 + TypeScript, Vite, TanStack Router + Query, Tailwind, shadcn/ui, Motion · installeerbaar als app (PWA) |
| **Backend** | C# · ASP.NET Core op **.NET 10 (LTS)** · onion-architectuur · EF Core + PostgreSQL · ASP.NET Core Identity · Hangfire · QuestPDF · officiële Claude-SDK voor C# |
| **Testen** | xUnit v3 (unit), Testcontainers (integratie met echte PostgreSQL), ArchUnitNET (architectuurregels), Vitest + Testing Library (frontend), Playwright (end-to-end) |
| **Kwaliteit** | SonarQube Cloud (gratis, ook op pull requests) met quality gate, analyzers met *warnings as errors*, ESLint, Trivy (beveiligingsscan van images) |
| **CI/CD** | GitHub Actions op GitHub-runners (gratis voor een publieke repo), uitrol via Tailscale · images in GHCR · `main` → automatisch naar **test** · versietag `v1.2.3` → **productie** |
| **Hosting** | Proxmox: VM's `test` en `prod`, aangemaakt met OpenTofu · Docker Compose · Cloudflare Tunnel (geen open poorten) |
| **Automatisatie** | Shellscripts voor alles: VM aanmaken, server inrichten, ontwikkelen, testen, uitrollen, terugrollen, back-up en herstel |

---

## 2. Wat Werfboek doet

### Kern (versie 1.0)
1. **Offertes** – snel een offerte opbouwen uit je eigen artikelen, tarieven en sjablonen. Mooie PDF. Je klant aanvaardt online via een link. Een aanvaarde offerte wordt met één tik een project.
2. **Scannen** – foto van een leverbon of kasticket → de app leest leverancier, artikelen, aantallen en prijzen. Jij kijkt het na en koppelt het aan een project.
3. **Artikelen en prijzen** – elke gescande bon werkt je **artikellijst** bij met de laatste aankoopprijs. Je offertes rekenen dus altijd met actuele prijzen.
4. **Projecten** – materiaal, uren, kosten, wat je kan factureren en je winst. **Nacalculatie:** offerte versus werkelijkheid ("je zat 12% boven je geschatte materiaal").
5. **Werkuren** – timer of snel ingeven, per persoon en per project.
6. **Facturen** – van een offerte of project: voorschotfactuur, tussentijdse factuur en eindfactuur. PDF met eigen huisstijl, gestructureerde mededeling en betaal-QR.
7. **Klanten** – particulier of bedrijf.
8. **Accounts en bedrijven** – een bedrijf meldt zich aan, de eigenaar nodigt medewerkers uit, en elke rol ziet alleen wat hij mag zien.
9. **Overzicht** – openstaand geld, lopende werven, offertes die wachten, omzet en kosten.

### Uitbreidingen (per bedrijf aan of uit te zetten)
| Uitbreiding | Wat |
|---|---|
| **Peppol e-facturatie** | Facturen aan Belgische bedrijven als e-factuur versturen, en aankoopfacturen automatisch inlezen. Wettelijk nodig voor B2B (zie §9). |
| **Werfboek-assistent** | Vragen in gewone taal: "Hoeveel tegellijm kocht ik dit jaar?" of "Maak een offerte voor een badkamer van 6 m² zoals die van Peeters". |
| **Uren inspreken** | "Vier uur badkamer Peeters, voegwerk" → uren ingevuld. |
| **Pushmeldingen** | "Offerte aanvaard", "Factuur betaald", "Factuur vervalt morgen". |
| **Boekhouder-export** | Maandelijkse ZIP met alle aankoop- en verkoopdocumenten voor je boekhouder. |
| **Agenda/planning** | Wie werkt waar, deze week. |
| **Klantenportaal** | Je klant ziet zijn offertes, facturen en de voortgang van de werf. |

---

## 3. Accounts, bedrijven en rechten (multi-tenant)

```
Bedrijf "Tegelwerken Janssens"      Bedrijf "Dakwerken Peeters"
 ├─ eigenaar: Jan                    ├─ eigenaar: Lies
 ├─ medewerker: Tom                  └─ (eigen klanten, offertes, ...)
 └─ klanten, offertes, projecten,
    bonnen, uren, facturen
```

- Elke tabel heeft een kolom `organisatie_id`. De backend zet die **altijd zelf** op basis van wie ingelogd is (`ICurrentUser`), nooit op basis van wat de browser doorstuurt.
- **Eerste slot:** een *global query filter* in EF Core voegt automatisch `WHERE organisatie_id = …` toe aan elke query.
- **Tweede slot:** **row-level security in PostgreSQL**. Zelfs bij een programmeerfout in de code kan een bedrijf de gegevens van een ander bedrijf niet lezen.
- **Aanmelden:** een nieuw bedrijf vult het aanmeldformulier in. Jij keurt het goed als **platformbeheerder** (zo houd je misbruik en spam buiten).
- **Rollen binnen een bedrijf:**

| Rol | Mag |
|---|---|
| Eigenaar | Alles, ook abonnement, uitbreidingen en het bedrijf verwijderen |
| Beheerder | Alles behalve het bedrijf zelf beheren |
| Medewerker | Eigen uren, bonnen scannen; geen prijzen, marges of winst |

- **Veiligheid:** ASP.NET Core Identity met wachtwoorden gehasht, 2FA met een authenticator-app (verplicht voor eigenaars), blokkering na te veel mislukte pogingen, en wachtwoord vergeten per e-mail. De sessie is een **beveiligde cookie** (HttpOnly, Secure, SameSite), geen token in de browseropslag.
- **Jij als platformbeheerder** ziet bedrijven en gebruik (aantal scans, opslag), **niet** hun facturen of klanten, tenzij ze je voor ondersteuning tijdelijk toegang geven.

---

## 4. Offertes

### Opbouwen
- **Uit je artikellijst:** zoek "tegellijm" → de laatste aankoopprijs uit je gescande bonnen + je marge wordt de verkoopprijs.
- **Arbeid:** aantal uren × uurtarief, of een eenheidsprijs per m² of per stuk.
- **Sjablonen:** "Badkamer volledig", "Dakgoot vervangen"… met vaste blokken die je alleen nog aanpast.
- **Hoofdstukken:** afbraak, ruwbouw, afwerking, elk met een subtotaal.
- **Opties:** "Optie: vloerverwarming + € 1.450" die de klant zelf kan aan- of uitvinken.
- **Met de assistent (uitbreiding):** je beschrijft de klus, en Werfboek stelt een eerste versie van de offerte op uit je eigen artikelen en eerdere offertes. **Jij kijkt altijd na.**

### Versturen en aanvaarden
- PDF in je huisstijl en een **link** waarop de klant de offerte bekijkt, opties kiest en online **aanvaardt** (naam, datum, vinkje "akkoord met de voorwaarden"). Werfboek bewaart wie, wanneer en welke versie.
- Geldigheidsduur (bv. 30 dagen) met automatische herinnering.
- Elke wijziging maakt een nieuwe **versie** (Offerte 2026-018 v2). De oude blijft bewaard.

### Daarna
- Aanvaard → **project** aangemaakt met de offerte als budget.
- **Voorschotfactuur** (bv. 30%) met één tik.
- **Nacalculatie** tijdens en na de werf: gepland versus werkelijk, per hoofdstuk, voor materiaal en uren.
- Eindfactuur = offerte + meerwerken − voorschotten.

---

## 5. Facturen – Belgische regels

### Wat er op elke factuur moet staan (kern)
Werfboek vult dit automatisch in:
- het woord "Factuur", de datum en een **doorlopend volgnummer per bedrijf** (zonder gaten)
- gegevens en btw-nummer van het bedrijf, en IBAN
- gegevens van de klant (en btw-nummer als het een bedrijf is)
- datum van uitvoering
- per lijn: omschrijving, aantal, eenheidsprijs excl. btw en btw-tarief
- per tarief: maatstaf van heffing en btw-bedrag; daarna de totalen
- vervaldatum, gestructureerde mededeling en betaal-QR
- wettelijke vermeldingen waar nodig (**6% renovatie**, **btw verlegd**). Die teksten staan in de instellingen per bedrijf, niet in de code.

Een gemaakte factuur wordt nooit gewijzigd of verwijderd. Een fout corrigeer je met een **creditnota**.

**Laat een boekhouder de sjablonen één keer nakijken** voordat andere bedrijven ermee factureren.

### Peppol (uitbreiding, maar belangrijk)
- Sinds 1 januari 2026 moeten Belgische btw-plichtige bedrijven onderling factureren met een **e-factuur via Peppol** (UBL-formaat). Een PDF per mail is dan niet meer genoeg.
- Facturen aan **particulieren** mogen gewoon als PDF.
- Werfboek werkt dus van bij de start voor iedereen die vooral voor particulieren werkt. Bedrijven met zakelijke klanten moeten de Peppol-uitbreiding aanzetten, of hun factuur via een ander pakket versturen.
- **Hoe:** de uitbreiding maakt een UBL-bestand (Peppol BIS 3.0) en verstuurt het via de API van een Peppol-provider. Kies een provider die **meerdere bedrijven** onder één integratie ondersteunt, want elk bedrijf in Werfboek heeft zijn eigen Peppol-registratie.
- Zorg dat het datamodel daar al klaar voor is: btw-nummer, KBO-nummer en Peppol-ID bij bedrijf en klant, en btw-categorie per lijn.

---

## 6. Scannen

1. **Bon scannen** → de camera opent (`<input type="file" accept="image/*" capture="environment">`).
2. **Geen bereik op de werf?** De foto wordt op de gsm bewaard (IndexedDB) en automatisch opgeladen zodra er weer verbinding is.
3. De API slaat de foto op en zet een taak in de wachtrij. Je ziet meteen "Wordt gelezen…".
4. De **worker** (Hangfire-taak) verkleint de foto en stuurt ze naar de Claude API, met een vast JSON-schema.
5. Het resultaat wordt gecontroleerd met FluentValidation en dan met rekenwerk in het domein: kloppen de lijnen samen met het totaal? Velden waarover getwijfeld werd, worden gemarkeerd.
6. Jij kijkt het na → opslaan bij een project → de artikellijst wordt bijgewerkt.

**Kosten per bedrijf:** elke scan kost jou als platform een paar cent aan API-gebruik. Houd per bedrijf bij hoeveel scans er gebeuren en zet een **maandlimiet**, of reken het door in een abonnement.

---

## 7. Datamodel (kort)

```
organisatie     id, naam, adres, btw, kbo, iban, logo, kleuren, uurtarief, marge_pct,
                nummering (offerte/factuur), wettelijke_teksten, uitbreidingen[]
gebruiker       (ASP.NET Core Identity) + lidmaatschap(organisatie_id, rol, uurkost)
klant           organisatie_id, type, naam, adres, email, tel, btw, peppol_id
artikel         organisatie_id, naam, eenheid, laatste_aankoopprijs, leverancier,
                verkoopprijs_override, categorie
sjabloon        organisatie_id, naam, hoofdstukken + lijnen (json)
offerte         organisatie_id, nummer, versie, klant_id, status (concept|verstuurd|
                bekeken|aanvaard|geweigerd|verlopen), geldig_tot, totalen,
                aanvaard_door, aanvaard_op, publieke_token
offertelijn     offerte_id, hoofdstuk, artikel_id?, omschrijving, aantal, eenheid,
                prijs, btw_pct, optioneel, gekozen
project         organisatie_id, klant_id, offerte_id?, naam, werfadres, status
bon / bonlijn   organisatie_id, project_id, leverancier, datum, lijnen, foto,
                bron (scan|manueel|peppol), status (te_controleren|ok)
uren            organisatie_id, project_id, gebruiker_id, datum, start, stop, uren
factuur         organisatie_id, nummer, type (voorschot|tussentijds|eind|creditnota),
                klant_id, project_id, status, mededeling, totalen, pdf, ubl?
factuurlijn     factuur_id, omschrijving, aantal, eenheid, prijs, btw_pct, btw_categorie
gebruik         organisatie_id, maand, scans, assistent_vragen, opslag_mb
auditlog        organisatie_id, gebruiker_id, actie, wanneer, wat
```
Bedragen altijd als het value object `Geld` in het domein, opgeslagen als `bigint` in **centen**. Tabellen in de database heten in het Engels of Nederlands, maar consequent (zie CLAUDE.md).

---

## 8. Back-ups en veiligheid

**Back-ups: 3 kopieën, 2 soorten opslag, 1 buitenshuis.**
1. **Elke nacht:** `pg_dump` van de database + de bestandenmap, binnen de VM (30 dagen bewaren).
2. **Elke nacht:** een back-up van de hele VM met **Proxmox Backup Server** of `vzdump` naar een andere schijf.
3. **Elke week:** een versleutelde kopie **buitenshuis** (bv. Backblaze B2 of een schijf bij familie).
4. **Test eens per maand een herstel** in de test-VM. Een back-up die je nooit getest hebt, is geen back-up.

**Veiligheid:**
- Geen open poorten (Cloudflare Tunnel). Beheer alleen via Tailscale.
- Docker-images en Debian wekelijks bijwerken. Eerst in de test-VM.
- Een limiet op het aantal verzoeken per minuut op inloggen, scannen en de publieke offertelinks.
- Geheimen alleen in `.env` op de server.
- Een UPS (noodstroom) voor je server is een goede investering: een stroompanne tijdens het schrijven kan een database beschadigen.

**Als andere bedrijven je server gebruiken, ben jij verantwoordelijk voor hun gegevens (AVG/GDPR):**
- Een **privacyverklaring** en **gebruiksvoorwaarden** op de site.
- Een **verwerkersovereenkomst** met elk bedrijf (jij verwerkt de gegevens van hun klanten).
- Vermeld welke externe diensten gegevens zien: Anthropic (foto's bij scannen), Cloudflare, de e-mailprovider en later de Peppol-provider.
- Je server thuis kan uitvallen (stroom, internet). Zeg dat eerlijk, zeker in het begin, of verhuis later naar een server in een datacenter. Dankzij Docker kan dat zonder de code te veranderen.
- Vraag je er geld voor, dan is dit een dienst die je als onderneming levert. Bespreek dat met je boekhouder.

---

## 9. Bouwvolgorde

Elke fase gaat via een pull request door de volledige CI (tests + SonarQube) en komt eerst op **test** voordat er een versietag naar **productie** gaat.

| Fase | Wat | Klaar als |
|---|---|---|
| 0 | Proxmox-VM's (OpenTofu), Tailscale, SonarQube Cloud, lege oplossing (onion) + lege frontend, CI/CD groen tot op test en prod | Een "Hallo"-pagina staat automatisch op test.werfboek.be en, na een tag, op werfboek.be |
| 1 | Identity: bedrijf aanmelden, goedkeuring, uitnodigen, rollen, 2FA; multi-tenant met query filters + RLS | Architectuur- en isolatietests groen: bedrijf A ziet nooit iets van B |
| 2 | Bedrijfsinstellingen, klanten, artikelen | E2E: instellingen invullen en een klant aanmaken |
| 3 | **Offertes** + sjablonen + PDF (QuestPDF) + online aanvaarden | E2E: klant aanvaardt een offerte via de link |
| 4 | Projecten, uren, manuele bonnen, nacalculatie | Domeintests voor alle berekeningen |
| 5 | **Scannen** via Hangfire + Claude + offline wachtrij | 10 echte bonnen correct gelezen |
| 6 | **Facturen** (voorschot, eind, creditnota), mededeling, QR | Correcte PDF, nagekeken door een boekhouder |
| 7 | Overzicht, mails, platformbeheer, gebruikslimieten | Jij ziet het gebruik per bedrijf |
| 8 | Monitoring, back-ups getest, privacy en voorwaarden | Herstel getest op de test-VM |
| 9+ | Uitbreidingen: Peppol → assistent → push → inspreken → ... | Per uitbreiding |

---

## 10. Werken met Claude Code

1. `CLAUDE.md` staat in de hoofdmap; Claude Code leest het bij elke sessie. De documenten in `docs/` zijn de bron van waarheid.
2. **Eén fase per keer, altijd eerst een plan** (plan-modus). Keur het goed voordat er code komt.
3. **Test-first voor het domein:** laat Claude Code eerst de tests voor een regel schrijven (bv. "btw verlegd geeft 0 btw en de vermelding"), dan pas de code.
4. **Werk op een branch en maak een pull request.** CI draait alle tests; pas bij groen merge je.
5. Laat Claude Code lokaal `./scripts/test.sh all` draaien voordat het zegt dat iets klaar is.
6. Bij een fout in CI: kopieer de foutmelding uit GitHub Actions letterlijk naar Claude Code.

### Startprompt voor fase 0
```
Lees CLAUDE.md en alles in docs/ volledig.

Voer fase 0 uit:
1. Draai ./scripts/scaffold.sh om de backend-oplossing (onion) en de frontend aan te maken.
2. Vul de architectuurtests in (ArchUnitNET) volgens docs/ARCHITECTUUR.md §2.
3. Voeg in de API /health/live en /health/ready toe, en een endpoint GET /api/version.
4. Zorg dat ./scripts/test.sh all lokaal groen is en dat deploy/compose.yml
   met ./scripts/dev.sh up volledig opstart.
5. Een eenvoudige startpagina volgens docs/DESIGN.md die de versie van de API toont.

Maak eerst een plan en wacht op mijn akkoord.
```
