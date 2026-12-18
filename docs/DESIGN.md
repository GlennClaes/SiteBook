# Werfboek – DESIGN.md

Dit bestand beschrijft hoe Werfboek eruitziet en aanvoelt. Elk scherm, elke component en de factuur-template volgen deze regels. Twijfel je bij het bouwen? Dan wint dit document.

---

## 1. Uitgangspunten

1. **Gemaakt voor de werf.** Vuile of natte handen, werkhandschoenen, fel zonlicht, één hand vrij. Grote knoppen, sterk contrast, weinig typen.
2. **Duim eerst.** De belangrijkste acties staan onderaan het scherm, binnen bereik van je duim.
3. **Eén scherm, één taak.** Geen volle dashboards op de gsm. Op de laptop mag er meer naast elkaar staan.
4. **Cijfers zijn heilig.** Bedragen zijn altijd groot, rechts uitgelijnd en in hetzelfde formaat (`€ 1.234,56`).
5. **Niets verdwijnt zonder te vragen.** Verwijderen vraagt altijd om bevestiging en kan 10 seconden ongedaan gemaakt worden.

---

## 2. Kleuren

Het idee: **bouwplaats-oranje** op stevig donkerblauw-grijs, zoals een werfhek en een bouwkraan.

| Token | Licht | Donker | Gebruik |
|---|---|---|---|
| `--bg` | `#F4F5F7` | `#111418` | Achtergrond van de app |
| `--surface` | `#FFFFFF` | `#1B2027` | Kaarten, lijsten, vensters |
| `--ink` | `#14181F` | `#EEF1F4` | Gewone tekst |
| `--ink-soft` | `#5B6472` | `#9AA4B2` | Uitleg, labels, datums |
| `--line` | `#DDE1E6` | `#2C333D` | Scheidingslijnen |
| `--brand` | `#F26A1B` | `#FF7A2E` | Hoofdknop, actieve tab, scanknop |
| `--brand-ink` | `#FFFFFF` | `#111418` | Tekst op een oranje knop |
| `--steel` | `#1F2A37` | `#C9D3DF` | Koppen, kopbalk op de laptop |
| `--ok` | `#1E8E4E` | `#3CC77A` | Betaald, gecontroleerd |
| `--warn` | `#B7791F` | `#F0B44C` | Te controleren, vervalt binnenkort |
| `--bad` | `#C62828` | `#FF6B6B` | Te laat, fout, verwijderen |

**Status-kleuren** gebruik je altijd samen met een woord of icoon, nooit alleen als kleur (denk aan kleurenblinden):

| Status | Kleur | Label |
|---|---|---|
| Concept | `--ink-soft` | Concept |
| Bezig / verstuurd | `--brand` | Verstuurd |
| Betaald / klaar | `--ok` | ✓ Betaald |
| Vervalt binnen 7 dagen | `--warn` | Vervalt op 24/12 |
| Te laat | `--bad` | ! 12 dagen te laat |

Donkere modus volgt de instelling van het toestel. Er is ook een schakelaar in de instellingen (Automatisch / Licht / Donker).

---

## 3. Lettertypes

- **Inter** (Google Fonts) voor alles. Goed leesbaar op kleine schermen en duidelijke cijfers.
- **Cijfers in bedragen en tabellen:** `font-variant-numeric: tabular-nums;`, zodat de cijfers mooi onder elkaar staan.

| Stijl | Grootte gsm | Grootte laptop | Gewicht |
|---|---|---|---|
| Groot bedrag (bv. totaal) | 32px | 40px | 700 |
| Paginatitel | 24px | 28px | 700 |
| Sectietitel | 18px | 20px | 600 |
| Gewone tekst | 16px | 16px | 400 |
| Label / uitleg | 14px | 14px | 500 |
| Kleinst toegelaten | 13px | 13px | 500 |

Invoervelden zijn **altijd minstens 16px**, anders zoomt de iPhone automatisch in.

---

## 4. Ruimte, vormen en aanraken

- Ruimte in stappen van 4: `4, 8, 12, 16, 24, 32, 48`.
- Afstand tot de rand van het scherm op de gsm: 16px.
- Afgeronde hoeken: kaarten `12px`, knoppen `10px`, badges `999px` (pil).
- **Aanraakdoelen minstens 48×48px** (dat is meer dan de gebruikelijke 44px, omwille van handschoenen).
- Schaduw alleen op zwevende elementen (de scanknop, de onderste balk, vensters). Gewone kaarten hebben een 1px-rand in `--line`.
- Bewegingen kort (150–200 ms) en uit bij `prefers-reduced-motion`.

---

## 5. Indeling

### Gsm (tot 768px)
```
┌──────────────────────────┐
│ Titel             [⋯]    │  ← kopbalk, 56px, blijft bovenaan
├──────────────────────────┤
│                          │
│   inhoud (scrollt)       │
│                          │
│                          │
├──────────────────────────┤
│ Overzicht Offertes (◉) Werven Meer │  ← onderbalk, 64px + veilige zone
└──────────────────────────┘
                 ↑ grote oranje scanknop, 64px rond, steekt boven de balk uit
```

- **Onderbalk** met 5 vakken: Overzicht · Offertes · **Scan** (midden, groot, oranje) · Werven · Meer.
  - Voor een **medewerker** wordt *Offertes* vervangen door *Uren*, want hij maakt geen offertes.
  - De urentimer staat ook op Overzicht en in elke werf; klanten, facturen, artikelen en instellingen zitten onder *Meer*.
- Houd rekening met de notch en de thuisbalk van de iPhone: `padding-bottom: env(safe-area-inset-bottom)`.
- Primaire actie van een scherm = een brede knop onderaan, boven de onderbalk.

### Laptop (vanaf 1024px)
- Linkerzijbalk (240px) met dezelfde onderdelen in plaats van de onderbalk.
- Inhoud maximaal 1200px breed.
- Lijsten worden tabellen; een project opent een detailpaneel rechts.

---

## 6. Componenten

### Knoppen
| Soort | Uitzicht | Gebruik |
|---|---|---|
| Hoofdknop | Oranje vlak, witte tekst, 52px hoog, volle breedte op gsm | Eén per scherm: Opslaan, Factuur maken |
| Tweede knop | Rand `--line`, tekst `--ink` | Annuleren, Bewerken |
| Gevaar | Tekst `--bad`, geen vlak | Verwijderen |
| Scanknop | Rond, 64px, oranje, camera-icoon, schaduw | Altijd zichtbaar in de onderbalk |

Een knop die bezig is, toont een draaiend icoon en is uitgeschakeld (niet twee keer drukken).

### Kaarten (lijst-item)
```
┌───────────────────────────────────────┐
│ Badkamer Peeters          [Bezig]     │
│ Kerkstraat 12, Lier                   │
│ Materiaal € 2.340   Uren 31,5   ─────  │
│ Te factureren           € 5.912,40 →   │
└───────────────────────────────────────┘
```
Hele kaart is aantikbaar. Bedrag rechts, groot en vet.

### Invoervelden
- Label altijd **boven** het veld, nooit enkel als placeholder.
- Bedragen: `inputmode="decimal"`, aanvaardt zowel `12,50` als `12.50`.
- Uren: `inputmode="decimal"` + snelknoppen `+0,5` `+1` `+4` `+8`.
- Datums: standaard "vandaag", met snelkeuze "gisteren".
- Foutmelding onder het veld in `--bad`, in gewone taal: "Vul een bedrag in", niet "Invalid input".

### Badges
Pilvorm, 13px, vet, met lichte achtergrond in de statuskleur (12% doorzichtig) en tekst in de volle kleur.

### Meldingen (toast)
Onderaan, boven de onderbalk, 4 seconden. Bij verwijderen: "Bon verwijderd · **Ongedaan maken**".

### Lege toestanden
Een eenvoudig lijnicoon, één zin uitleg en de knop om te beginnen. Bijvoorbeeld: "Nog geen bonnen voor dit project. **Scan je eerste bon**".

### Iconen
**Lucide** (lijniconen, 24px, 2px lijn). Geen emoji in de interface.

---

## 7. De belangrijkste schermen

### Overzicht
1. Groot: **Nog te ontvangen** `€ 12.480,00`, met daaronder "3 facturen · 1 te laat" in `--bad`.
2. Twee kleine tegels: *Omzet deze maand* en *Kosten deze maand*.
3. Lijst **Lopende werven** (max. 5 kaarten).
4. Lijst **Te controleren**: gescande bonnen die je nog moet nakijken (gele badge).

### Scannen (de belangrijkste flow)
1. Tik op de scanknop → de camera opent meteen.
2. Foto genomen → scherm "Bon wordt gelezen…" met de foto vaag op de achtergrond en een voortgangsbalk.
3. **Controlescherm:**
   - bovenaan de foto (tik = vergroten en inzoomen)
   - leverancier, datum, bonnummer
   - de lijnen als bewerkbare rijen (omschrijving, aantal × prijs = totaal)
   - totalen, met een groen vinkje als ze kloppen, anders een gele melding: "Lijnen samen € 412,30, bon zegt € 421,30. Kijk dit na."
   - keuze **project** (laatst gebruikte bovenaan) of "+ Nieuw project"
   - hoofdknop **Opslaan bij project**
4. Velden waarover de scan twijfelde, krijgen een gele rand.

### Project
- Kop: naam, klant, status-badge.
- Drie grote cijfers: **Kosten** · **Te factureren** · **Winst** (winst enkel zichtbaar voor de eigenaar).
- Tabs: Materiaal · Uren · Bonnen · Facturen.
- Hoofdknop: **Factuur maken**.

### Uren
- Grote timer met **Start**/**Stop** (blijft lopen als je de app sluit, want de starttijd staat op de server).
- Of snel ingeven: project, datum, uren (met snelknoppen), korte omschrijving.
- Weekoverzicht als horizontale balkjes per dag.

### Factuur maken
1. Lijnen zijn vooraf ingevuld: materiaal (met marge) en uren. Elke lijn kan aan of uit en is aanpasbaar.
2. Knop "Klein materiaal samenvoegen tot één lijn".
3. Btw-keuze per factuur: 21% · 6% renovatie · btw verlegd. De juiste wettelijke tekst komt er automatisch bij.
4. Voorbeeld van de PDF.
5. Hoofdknop: **Factuur aanmaken** → daarna **PDF delen / mailen**. Met de uitbreiding Peppol aan, en een bedrijf als klant: **Versturen via Peppol**.

### Offerte opbouwen
1. Kies klant en sjabloon (of "leeg").
2. Hoofdstukken als inklapbare blokken met hun subtotaal. Lijnen versleep je met een greep.
3. **+ Lijn** opent een zoekveld over je artikelen: typ "tegel" en je ziet de artikelen met hun laatste aankoopprijs (grijs) en verkoopprijs (vet).
4. Onderaan blijft een balk staan met **Totaal incl. btw** en je **marge in %** (alleen voor eigenaar en beheerder). Die wordt rood onder je minimummarge.
5. Hoofdknop: **Voorbeeld en versturen**.

### Offertepagina voor de klant (publieke link)
- Zonder inloggen. Logo en kleuren van **het bedrijf van de vakman**, niet van Werfboek (enkel een kleine "gemaakt met Werfboek" onderaan).
- Bovenaan: titel, totaalbedrag groot, geldig tot.
- Hoofdstukken leesbaar, opties met een schakelaar. Het totaal past zich meteen aan.
- Onderaan: naam, vinkje "akkoord met de voorwaarden" en de knop **Offerte aanvaarden**. Daarna een bevestigingsscherm met een kleine confetti-animatie en "Je ontvangt een bevestiging per mail."
- Knop **PDF downloaden** en **Vraag stellen** (mail naar de vakman).

### Nacalculatie (in het project)
Per hoofdstuk één horizontale balk: grijs = gepland, oranje = werkelijk. Loopt het werkelijke over het geplande, dan kleurt het stuk erboven `--bad`. Bovenaan een zin: "Materiaal 8% boven offerte, uren 3% onder."

### Platformbeheer (alleen voor jou)
Een aparte, sobere pagina in `--steel`: bedrijven met status (wacht op goedkeuring / actief / geblokkeerd), scans deze maand, opslag en laatste activiteit. **Geen** klant- of factuurgegevens.

---

## 7b. Wat Werfboek cool maakt

Cool betekent hier **snel, slim en met karakter**, niet druk. Elk effect moet iets zeggen.

- **Scan-moment.** Na de foto glijdt een oranje scanlijn over het beeld terwijl Claude leest. Daarna "vliegen" de gevonden lijnen één voor één uit de foto in de lijst (staggered, 40 ms per lijn).
- **Tellende bedragen.** Grote bedragen tellen op naar hun waarde (300 ms) wanneer het scherm opent of het bedrag verandert.
- **Werf-donker.** De donkere modus is een volwaardig thema, geen afterthought: diep antraciet, oranje dat licht geeft, cijfers in het wit. Standaard volgt hij het toestel, maar velen zullen hem gewoon aanlaten.
- **Vegen op lijsten.** Naar links vegen = archiveren of verwijderen (met ongedaan maken), naar rechts = "betaald" of "gecontroleerd".
- **Haptische feedback.** Een korte trilling bij opslaan en bij een fout, waar het toestel dat toelaat (Android). Op iPhone wordt dat stil overgeslagen.
- **Geen witte schermen.** Tijdens het laden staan er grijze "skelet"-blokken in de vorm van de inhoud, nooit een lege pagina met een draaiend wieltje.
- **Werkt zonder bereik.** Een klein wolk-icoon met een cijfer in de kopbalk toont hoeveel scans of uren nog opgeladen moeten worden. Zodra er bereik is, verdwijnt het met een vinkje.
- **Opdrachtenpalet op de laptop.** `Ctrl+K` (of `Cmd+K`) opent een zoekvak voor alles: "nieuwe offerte", "Peeters", "factuur 2026-042".
- **Mijlpalen.** Een offerte aanvaard of een factuur betaald geeft een korte, nette felicitatie (confetti één keer, 1,2 s). Niet vaker dan dat.
- **Eigen app-icoon en opstartscherm.** Een oranje vierkant met een gestileerd W-dak in wit. Het opstartscherm toont het icoon op `--steel`.
- **Animatie-regels:** alles 150–300 ms met `cubic-bezier(.2,.8,.2,1)`, nooit iets dat wacht op een animatie, en alles uit bij `prefers-reduced-motion`.

Gebruik voor animaties **Motion** (`motion/react`): `AnimatePresence` voor in- en uitvliegen, `layout` voor lijsten die herschikken, en `useSpring`/`animate` voor tellende bedragen. Componenten komen uit **shadcn/ui** (Radix + Tailwind) en worden aangepast aan de kleuren en maten hierboven. Iconen: `lucide-react`.

---

## 7c. Huisstijl per bedrijf

Elk bedrijf kan in de instellingen een **logo** en een **accentkleur** kiezen.
- De accentkleur komt in de **PDF's** en op de **publieke offertepagina**.
- **In de app zelf** blijft Werfboek-oranje de hoofdkleur, zodat de app overal hetzelfde werkt.
- Een gekozen kleur met te weinig contrast op wit wordt automatisch donkerder gemaakt voor tekst.

---

## 8. Offerte- en factuur-template (PDF, A4)

De **offerte** gebruikt dezelfde opbouw als de factuur hieronder, met deze verschillen:
- titel "OFFERTE", nummer + versie (2026-018 v2), "Geldig tot"
- lijnen gegroepeerd per **hoofdstuk** met subtotaal
- optionele posten in een apart blok "Opties", met hun eigen prijs
- onderaan: voorwaarden (uit de instellingen), en een vak "Voor akkoord" met naam, datum en handtekening, plus de link of QR-code naar de online aanvaardpagina

## 8a. Factuur-template (PDF, A4)

Rustig, zakelijk en goed afdrukbaar in zwart-wit.

```
┌──────────────────────────────────────────────────────┐
│ [LOGO]                                   FACTUUR      │
│ Bedrijfsnaam                          Nr. 2026-0042   │
│ Straat 1, 2500 Lier                   Datum 18/12/2026│
│ BTW BE0123.456.789                    Vervalt 17/01/2027│
│ IBAN BE00 0000 0000 0000                              │
├──────────────────────────────────────────────────────┤
│ Factuur aan                    Werf                   │
│ Klantnaam                      Badkamer Peeters       │
│ Adres                          Kerkstraat 12, Lier    │
│ BTW BE... (indien bedrijf)     Uitgevoerd 1–15/12/2026│
├──────────────────────────────────────────────────────┤
│ Omschrijving          Aantal  Eenh.  Prijs   Btw  Totaal │
│ ─────────────────────────────────────────────────── │
│ Tegellijm C2TE 25kg      6   zak   18,40  21%  110,40 │
│ Werkuren                31,5  uur   55,00  21% 1.732,50│
│ ...                                                   │
├──────────────────────────────────────────────────────┤
│                         Totaal excl. btw   € 4.886,28 │
│                         Btw 21%            € 1.026,12 │
│                         ─────────────────────────── │
│                         TE BETALEN         € 5.912,40 │
├──────────────────────────────────────────────────────┤
│ [QR betalen]  Gelieve te betalen voor 17/01/2027 op   │
│               BE00 0000 0000 0000 met mededeling      │
│               +++123/4567/89012+++                    │
│                                                       │
│ Wettelijke vermelding (6% / btw verlegd) indien nodig │
└──────────────────────────────────────────────────────┘
```

- Lettertype Inter, body 10pt, totaal 14pt vet.
- Eén accentkleur: `--brand` voor het woord FACTUUR en een dunne lijn boven het totaal. Alle rest is zwart of grijs.
- Marges van 18mm. Paginanummer "1/2" onderaan als de factuur langer is dan één pagina; kop van de tabel wordt herhaald.
- Bedrijfsgegevens, logo en wettelijke teksten komen uit de instellingen, niet uit de code.

---

## 9. Taal en toon

- **Vlaams-Nederlands**, eenvoudig en direct. Zeg "je", niet "u".
- Werkwoorden op knoppen: "Opslaan", "Factuur maken", "Bon scannen". Niet "OK" of "Verzenden".
- Bedragen: `€ 1.234,56` (punt voor duizendtallen, komma voor decimalen, spatie na €).
- Datums: `18/12/2026`; in lijsten mag "vandaag", "gisteren" of "ma 14/12".
- Uren: `31,5 u`.
- Foutmeldingen zeggen wat er mis is én wat je moet doen: "Geen verbinding met Werfboek. Staat je laptop aan? Probeer opnieuw."

---

## 10. Toegankelijkheid

- Contrast tekst minstens 4,5:1, grote cijfers en knoppen minstens 3:1. Test ook buiten in de zon.
- Alles werkt met het toetsenbord op de laptop, met een duidelijke focusrand (2px `--brand`).
- Iconen zonder tekst krijgen een `aria-label`.
- Geen informatie enkel via kleur (zie statussen).
