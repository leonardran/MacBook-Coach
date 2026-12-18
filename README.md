# MacBook Coach

[![CI](https://github.com/leonardran/MacBook-Coach/actions/workflows/ci.yml/badge.svg)](https://github.com/leonardran/MacBook-Coach/actions/workflows/ci.yml)
[![MIT-licentie](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white)](#installeren-vanaf-de-bron)
[![Swift 5.9](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)](Package.swift)

Een pixel-art sportcoach in je macOS-menubalk. Hij houdt je focus-timer bij, fluit je
terug als je afhaakt, en doet met één klik het opruimwerk dat je zelf blijft uitstellen.

![De vijf coach-standen](docs/sprites.png)

![Dashboard](docs/dashboard.png) ![Melding](docs/melding.png)

Geschreven in Swift (AppKit, geen Xcode nodig — alleen de Command Line Tools), met een
echte app-bundel zonder Dock-icoon (`LSUIElement`). Nederlands, English en Deutsch.

> **Installeren?** Download
> [`MacBook Coach installeren.command`](https://github.com/leonardran/MacBook-Coach/releases/latest)
> uit de laatste release en dubbelklik het bestand.
> Zie [Eén bestand](#één-bestand-installeren-én-bijwerken).

<details>
<summary><b>English</b> — what is this?</summary>

MacBook Coach is a pixel-art coach that lives in your macOS menu bar. It turns a Pomodoro
focus timer into a game: the coach cheers you on, blows the whistle when you wander off, and
keeps score of your day. In one click it holds distracting apps and websites back while you
focus, turns on Do Not Disturb, tidies your Downloads/Desktop/Documents folders into
subfolders, cleans pasted text, and runs a MacBook check-up (battery, free memory, heavy
apps). It keeps a today/tomorrow to-do list (paste homework from Magister or any app), can
fetch homework from Magister, and can plan WhatsApp messages. It speaks Dutch (default),
English and German, and comes in two themes: Liquid Glass (SwiftUI) and pixel art.

Built with Swift and AppKit — no Xcode needed, only the Command Line Tools (macOS 13+).

**Install:** download `MacBook Coach installeren.command` from the
[latest release](https://github.com/leonardran/MacBook-Coach/releases/latest) and
double-click it. Or build from source: `./Scripts/run.sh` (build + start) or
`./Scripts/install.sh` (build + install to /Applications). `--selftest` runs the
headless checks. The rest of this README is in Dutch.

MIT licensed — see [LICENSE](LICENSE).

</details>

---

## Inhoud

- [Eén bestand: installeren én bijwerken](#één-bestand-installeren-én-bijwerken)
- [Installeren vanaf de bron](#installeren-vanaf-de-bron)
- [Wat hij doet](#wat-hij-doet)
- [Mappenstructuur](#mappenstructuur)
- [De coach: sprite-sheet en eigen plaatjes](#de-coach-sprite-sheet-en-eigen-plaatjes)
- [Zelf dingen toevoegen](#zelf-dingen-toevoegen)
- [Ontwikkelen en controleren](#ontwikkelen-en-controleren)
- [Hoe het werkt (kort)](#hoe-het-werkt-kort)
- [Icoon](#icoon)
- [Licentie](#licentie)

---

## Eén bestand: installeren én bijwerken

**Er is één bestand om te downloaden:**

```
MacBook Coach installeren.command
```

Dat is alles. Dubbelklikken = installeren. Bestaat er al een installatie, dan wordt die
vervangen: **opnieuw downloaden en dubbelklikken is de update.** Bij het starten print het
bestand zijn versie; die versie staat ook in `install.json` en in het instellingenvenster.

Het bestand staat in `dist/` na `./Scripts/make-installer.sh` en hangt aan elke
[release op GitHub](https://github.com/leonardran/MacBook-Coach/releases). Opnieuw maken na een wijziging:

```bash
./Scripts/make-installer.sh          # maakt één nieuwe installer, ruimt de oude op
```

Het script doet: bron uitpakken naar `~/Library/Application Support/MacBookCoach/src`,
bouwen, de app-bundel in `/Applications` zetten (valt terug op `~/Applications` als dat
niet mag), en de app starten. De oude app wordt pas vervangen als het bouwen gelukt is.
Na afloop staat in `install.json` waar de bron staat — daarmee kan de app zichzelf bijwerken.

`dist/MacBook Coach.zip` is alleen de bron, voor ontwikkelen. Die heb je **niet** nodig om
de app te installeren.

### Als dubbelklikken niet lukt

Een gedownload `.command`-bestand is soms zijn uitvoer-recht kwijt, of macOS blokkeert het
omdat het niet ondertekend is. Twee oplossingen, in volgorde:

1. **Rechtsklik → Open** en daarna nog een keer "Open".
2. Of in Terminal:

```bash
cd ~/Downloads
chmod +x "MacBook Coach installeren"*.command
bash "MacBook Coach installeren"*.command
```

Andere plekken of niet starten kan met omgevingsvariabelen:

```bash
APP_DIR=~/Applications NO_LAUNCH=1 bash "MacBook Coach installeren"*.command
```

### De bijwerk-knop in de app

De app onthoudt waar zijn bron staat. Zolang die bronmap bestaat, staat er in het dashboard
(een **BIJWERKEN**-knop, in beide thema's) en in het menu altijd een
bijwerk-knop. In het dashboard staat hij bovenaan, onder de timer-knoppen (en ook in de
kleine stand blijft hij staan), dus je hoeft het paneel niet te scrollen. Is de bron nieuwer
dan de app, of is de app op schijf opnieuw gebouwd nadat deze coach startte, dan heet hij
**↑ BIJWERKEN** (en "Bijwerken — nieuwe versie beschikbaar"); anders staat er gewoon
**BIJWERKEN** zodat je opnieuw kunt bouwen en herstarten om de nieuwste versie te halen. Eén
klik: de app bouwt zichzelf opnieuw, vervangt zijn eigen bundel en herstart. Dat gebeurt in
een los script, zodat het vervangen niet misgaat terwijl de app draait; mislukt het bouwen,
dan blijft de oude app gewoon staan.

Die knop werkt zolang de bronmap bestaat — dus na `./Scripts/install.sh`, `./Scripts/run.sh`
of de installer. Is er geen bron (app van een andere Mac gekopieerd), dan zegt de coach dat
je het installer-bestand moet gebruiken.

---

## Installeren vanaf de bron

```bash
git clone https://github.com/leonardran/MacBook-Coach.git
cd MacBook-Coach

./Scripts/run.sh        # bouwen + direct starten (sluit een oude coach eerst af)
./Scripts/install.sh    # bouwen + in /Applications zetten (APP_DIR=~/Applications kan ook)
```

`open "build/MacBook Coach.app"` op een coach die al draait, brengt alleen het oude proces
naar voren — je ziet de nieuwe build dan niet. Daarom sluit `run.sh` eerst een draaiende
coach af (netjes via *MacBook Coach afsluiten*, anders met `pkill`) en start daarna de
nieuwe. In de app zelf doe je hetzelfde met één klik op **↑ BIJWERKEN** (of in het
menu → *Bijwerken*): die bouwt, vervangt en herstart.

Of handmatig:

```bash
swift build -c release
./Scripts/build.sh release       # maakt build/MacBook Coach.app
open "build/MacBook Coach.app"
```

De coach staat daarna rechtsboven in de menubalk. **Klik** = het dashboard openen of sluiten,
**rechtsklik of ⌥-klik** = het menu. Daarin start je focus of pauze met je standaardduur
(één klik) of met een eigen duur, zie je de resterende tijd, het doel, je voortgang van
vandaag en de lijst, en staan de 1-klik acties, de schakelaars en bijwerken. De lijst van
vandaag staat er ook in: elk open punt met zijn tijd, aanklikken vinkt het af (of weer
open). Onder *COACH → Tegenhouden tijdens focus* klapt een submenu open met vinkjes voor
precies dezelfde apps en websites als in Instellingen, plus *Meer in Instellingen…* — zo
zet je het aan of uit waar je ook de timer start. De menubalk
en het menu wachten niet op de schijf: de bijwerk-stand komt uit de cache en wordt op de
achtergrond nagelopen. Afsluiten doe je onderaan dat menu.

Vereist: macOS 13 of nieuwer, en de Command Line Tools (`xcode-select --install`).

### Wat je zelf moet toestaan

| Functie | Toestemming |
| --- | --- |
| Focus-modus die apps wegzet | geen (verbergen) / bij "echt afsluiten" vraagt macOS niets, maar de app kan werk verliezen |
| Niet Storen aanzetten | betrouwbaar via een eigen Shortcut (zie hieronder); de klassieke methode werkt niet op elke macOS-versie |
| Tabbladen tellen bij check-up | Automatisering (Privacy en beveiliging → Automatisering) — staat standaard uit |
| Websites dichtklappen tijdens focus | Automatisering (dezelfde toestemming; Safari, Chrome, Edge en Brave) |
| Mappen opruimen | toegang tot de gekozen mappen (Downloads, Bureaublad, Documenten, …) — macOS vraagt het de eerste keer; aan te zetten bij Instellingen → *Opruimen & check-up* |
| Delen via Diensten of links | geen; een nieuwe dienst staat soms nog uit bij Systeeminstellingen → Toetsenbord → Sneltoetsen → Diensten |
| Magister huiswerk ophalen | internet; je logt in via het Magister-inlogscherm, de app bewaart alleen een vernieuw-token in Application Support |
| Appje plannen voor een naam | Contacten (Privacy en beveiliging → Contacten) — alleen om het telefoonnummer op te zoeken; bij een nummer is het niet nodig |
| Appje zelf versturen | Toegankelijkheid (Privacy en beveiliging → Toegankelijkheid) én Automatisering voor Systeemgebeurtenissen — macOS vraagt het de eerste keer; zonder staat de tekst klaar om zelf op Enter te drukken |

**Niet Storen goed instellen:** maak in de Shortcuts-app een shortcut "Focus aan" (actie
*Stel Focus in* → Aan) en eventueel "Focus uit". Vul de naam in bij Instellingen →
*Niet Storen-shortcut*. Zonder shortcut probeert de app de klassieke `defaults`-methode en
zegt hij eerlijk dat je moet controleren of het gewerkt heeft.

---

## Wat hij doet

**Menubalk-icoon** — verandert mee met de stand: `idle`, `focus`, `alarm`, `pause`, `good`.
Staat er een doel ingesteld, dan staat dat in de menubalk (met de timer ernaast als die loopt)
tot je het afvinkt.

**Dashboard (klik op het icoon)** — stand, sarcastische coach-opmerking, productiviteitspercentage
met blokjesbalk (focus-minuten van vandaag tegen je dagdoel), de Pomodoro-timer en de knoppen
*Taak klaar*, *Pauze (5 min)*, *Instellingen*, het doel van vandaag en de lijst met taken.
Het staat als los paneel rechtsboven: het blijft staan als je ergens anders klikt, je sleept
het waar je wilt, de rode knop sluit het en het menubalk-icoon opent het weer. Zolang het
paneel open is, kijkt de coach in de kop een beetje rond.

**Twee thema's** — het dashboard bestaat in twee uitvoeringen, en je wisselt wanneer je wil:

| Thema | Wat je ziet |
| --- | --- |
| **Liquid Glass** (standaard) | Nieuw, in SwiftUI: materiaal dat het bureaublad erdoor laat, ronde kaarten, SF-letter, `ProgressView`, echte macOS-knoppen (`.glass` op macOS 26) en de standaard menuutjes. Ook het instellingenvenster is dan in Liquid Glass. |
| **Pixel** | Het oude paneel: harde randen, monospace, papier en rood; het instellingenvenster is dan het pixelvenster. |

![Liquid Glass, licht](docs/glas-licht.png) ![Liquid Glass, donker](docs/glas-donker.png)

Wisselen kan op drie plekken: het menu-balkmenu → **Thema**, Instellingen → **WEERGAVE → Thema**
(het segmented besturingselement), of meteen in het paneel via het `⋯`-menu rechtsboven.
Het wisselt direct — de timer en de lijst staan in de engine, dus er gaat niets verloren.
Je keuze staat in `settings.json` (`"theme" : "glass"`) en blijft dus bewaard; zonder keuze
krijg je Liquid Glass, ook als een oude `settings.json` nog geen thema had. Een openstaand
instellingenvenster blijft staan tot je het sluit; open je het opnieuw, dan volgt het je thema.

Het glass-dashboard zet dezelfde gegevens in een rustiger jasje: `In focus` met de grote
tijd, het doel, de daglijst met dezelfde vinklijst-acties, en per taak een `⋯` voor wijzigen
of verwijderen. Glas begint iets breder (380 punten) omdat het luchtiger leest; sleep je het
smaller, dan blijft die breedte van jou.

**Drie talen** — de app spreekt Nederlands (standaard), Engels en Duits:

| Taal | Wat je ziet |
| --- | --- |
| **Nederlands** (standaard) | Alle teksten zoals ze in deze README staan. |
| **English** | Dashboard, menu, meldingen, coach-opmerkingen, 1-klik acties en beide instellingenvensters in het Engels. |
| **Deutsch** | Idem in het Duits (inclusief de daglijst-koppen en de datumregel). |

Wisselen kan in het menu-balkmenu → **Taal** (met een vinkje bij de huidige taal) of in
Instellingen → **TAAL → Taal**. Het wisselt meteen: de timer en de lijst blijven staan,
alleen de teksten veranderen; je hoeft de app niet opnieuw op te starten. Je keuze staat in
`settings.json` (`"language" : "nl"`, `"en"` of `"de"`); oude bestanden zonder taal krijgen
Nederlands. De teksten staan per taal bij elkaar in `Language.swift`, met `L.t("...")` en
`L.f("Focus starten (%d min)", 25)` in de code; de coach-opmerkingen staan in drie talen
in `CoachLines.swift`. Een tekst zonder vertaling valt terug op het Nederlands, dus er kan
niets kwijtraken.

**Klein of groot** — rechtsboven in de kop staat **KLEIN**: één klik klapt het paneel in tot
alleen de kop, de timer en de knoppen (*GROOT* klapt het weer open; de keuze blijft bewaard).
Aan de rand slepen maakt het paneel smaller of breder (336–560 punten): de tekst wrapt mee,
de hoogte volgt de inhoud en het scherm, en wat niet past scrolt.

**Checklist (in het paneel)** — je huiswerk van **vandaag** én van **morgen** (en verder
vooruit), in twee groepen onder elkaar: `VANDAAG` en `MORGEN` (een dag verderop heet
`ZA 19 DEC`). Per regel een vinkje, de tekst, een tijd en een kruisje om hem weg te halen.
Onderaan typ je iets nieuws en druk je op Enter: een tijd mag erbij (`09:30`, `930`,
`9u30` of `9`), en zet je `morgen:` of een datum ervoor (`morgen: Biologie hoofdstuk 3`,
`wo 17 dec: Wiskunde`), dan komt hij op die dag te staan. Klik op een regel om de tekst of
de tijd aan te passen; Enter of ergens anders klikken bewaart het. Binnen een groep staan
de regels op tijd gesorteerd, de rest daaronder. Afvinken zet een groen vinkje en haalt de
regel door. Bij een nieuwe dag verdwijnen de afgevinkte regels, schuiven de open regels van
vandaag mee, en wordt wat voor morgen stond nu `VANDAAG`. Alles staat in
`~/Library/Application Support/MacBookCoach/todos.json` (`day` per regel; `nil` = vandaag).
Oude regels met de datum in de titel (`wo 17 dec: Wiskunde`) worden bij het laden vanzelf
goed gezet. Snel iets toevoegen zonder het paneel: menu → **Nieuwe taak op de lijst…**
(⌘T), of **Afgevinkte taken wissen** als de lijst vol afgevinkte regels staat.

**De opties uit het menu staan ook in het paneel** — onder de lijst vind je alles wat je
anders met rechtsklik op het icoon kiest: *Focus met eigen duur…* en *Pauze met eigen
duur…*, *Huiswerk ophalen* (Magister) en *Afgevinkt wissen*, de 1-klik acties
(*Focus-modus aan*, *Mappen opruimen*, *Tekst opschonen*, *MacBook check-up*), de
coach-schakelaars (*Coach loopt over je scherm*, *Tegenhouden tijdens focus*) en dezelfde
vinklijst met apps en websites als in Instellingen, met de velden *App-ID* en
*Website-URL*. Het menu met rechtsklik blijft bestaan als snelkoppeling. In de kleine
stand (*KLEIN*) klappen deze opties weg.

**Huiswerk uit Magister of een andere app** — overtypen hoeft niet. Kopieer de huiswerktekst
uit Magister (of Somtoday, een notitie, een appje van een klasgenoot) en druk in de lijst op
**PLAK**, of kies in het menu **Klembord op de lijst** (⌘V). De tekst wordt omgezet in taken:
één per regel, met streepjes en koppen eraf, het vak ervoor (`Wiskunde: § 4.2 opdracht 12`)
en een tijd (`09:30`) in de tijdkolom. Een datum als die erbij staat — `Inleveren: maandag
13 januari`, of een kop als `Huiswerk: morgen` — zet hem onder `MORGEN` of onder die dag,
met de titel gewoon netjes. Een regel als `Inleveren: maandag 13 januari` hoort bij de taak
erboven; titels die er al op staan (ook afgevinkt) worden overgeslagen. Uit een andere app:
selecteer de tekst en kies rechtsklik → **Diensten** → **Zet op de lijst van MacBook Coach**
(of Systeeminstellingen → Toetsenbord → Sneltoetsen → Diensten als hij daar nog uit staat).
Vanuit Shortcuts of een andere app kan het ook met een link:
`macbookcoach://add?title=Wiskunde%20%C2%A7%204.2&time=09:30`,
`macbookcoach://import?text=...` of `macbookcoach://import` (leest het klembord).

**Zelf in Magister kijken (huiswerk voor morgen)** — menu → **Magister koppelen…** (of
Instellingen → MAGISTER → **INLOGGEN**). Je logt in op het echte Magister-inlogscherm;
de app bewaart alleen een vernieuw-token (geen wachtwoord) in
`~/Library/Application Support/MacBookCoach/magister.json`, alleen voor jou leesbaar.
Daarna haalt de coach bij het starten en elke 30 minuten het huiswerk voor morgen op:
afspraken met huiswerk (en openstaande opdrachten die morgen ingeleverd moeten worden)
komen als nieuwe taken op de lijst, met `di 16 dec: Wiskunde: …` ervoor. Handmatig:
menu → **Huiswerk voor morgen ophalen** (⌘M) of Instellingen → **NU OPHALEN**.
Uitzetten: menu → **Magister loskoppelen**; automatisch ophalen staat aan te zetten bij
Instellingen → MAGISTER. Dit gebruikt Magister's eigen (niet-officiële) app-koppeling;
je hebt internet en een geldig Magister-account nodig.

**De coach loopt over je scherm** — de cartooncoach van 104 punten die onderaan over je
scherm wandelt: zijn benen komen om de beurt van de grond (een echt loopje), zijn lijf leunt
schuin om de heupen naar de kant waar hij op staat en zakt mee met elke stap, met een schaduw
die krimpt als hij een been optilt. Bij een pauze staat hij op (het zittende plaatje loopt
niet). Hij draait om aan de rand, blijft af en toe staan en zegt iets in een tekstballon;
hij hangt boven je vensters maar is klik-door: hij pakt nooit je muis of toetsenbord af, en
hij volgt je naar elke ruimte. Uitzetten: menu → *Coach loopt over je scherm*.

**1-klik acties (menu)**

| Actie | Wat het doet |
| --- | --- |
| Focus-modus aan | Verbergt (of sluit) je afleidende apps, zet Niet Storen aan en start de focus-timer. |
| Mappen opruimen | Sorteert losse bestanden in Downloads, Bureaublad en Documenten (en eventueel Afbeeldingen, Muziek en Films) in `Afbeeldingen`, `Video's`, `Documenten`, `Audio`. |
| Tekst opschonen | Haalt opmaakresten, dubbele spaties, tabs, nbsp's en sluwe aanhalingstekens van je klembord. |
| MacBook check-up | Batterij, vrij geheugen, open apps (en optioneel tabbladen); vraagt of de zwaarste app dicht mag. |
| Snel doel instellen | Eén hoofddoel dat in de menubalk blijft staan tot je het afvinkt. |
| Appje plannen… | Plant een WhatsApp-bericht: aan wie, hoe laat (bijv. `12:00`) en de tekst (`Kom je naar school`). Tijd leeg = meteen. |
| Openen… | Opent een app (`Edge`), map (`Downloads`, `Bureaublad`, …) of website (`magister.net`). |
| Andere apps sluiten… | Sluit alle andere open apps af, na een vraag; de coach blijft open. |

**Geplande appjes (WhatsApp)** — kies *Appje plannen…* (in het menu of in het paneel) en vul
in: aan wie (kies een naam uit Contacten — dezelfde namen als in WhatsApp en Apple Berichten —
of typ een nummer, bijv. `06 1234 5678`), hoe laat (bijv. `12:00`, mag
leeg voor meteen) en de tekst (bijv. `Kom je naar school`). Op die tijd opent de coach WhatsApp
met de tekst en drukt hij zelf op Enter; hij zegt er iets van en de teller loopt mee. Een appje van
vandaag dat nog niet verstuurd is, gaat bij een nieuwe dag weg. Ze staan in
`~/Library/Application Support/MacBookCoach/messages.json`. Bij een telefoonnummer gaat het
appje direct naar die chat; bij een naam zoekt de coach het nummer op in Contacten (de eerste
keer vraagt macOS om toegang: Privacy en beveiliging → Contacten) en opent hij anders WhatsApp
met de tekst klaar, dan kies je zelf de chat. Zonder WhatsApp-app op deze Mac opent hij de
webversie (`wa.me`); daar druk je zelf op verzenden. Typ je een naam die niet in
Contacten staat, dan typt de coach die in de WhatsApp-kiezer, opent hij de eerste chat
en verstuurt hem; lukt dat niet, dan kies je zelf de chat. Voor zelf versturen moet *MacBook Coach*
aan staan bij Privacy en beveiliging → Toegankelijkheid en Automatisering → Systeemgebeurtenissen
(macOS vraagt het de eerste keer), en in WhatsApp moet *Enter is send* aan staan (standaard). Lukt
het niet, dan staat de tekst klaar en zegt de coach waarom.

In het menu start je focus of pauze ook met een eigen aantal minuten: het getal staat
klaar, typen en Enter (focus 1–240, pauze 1–60). Een waarde buiten het bereik valt
terug binnen het bereik.

**Opruimen: welke mappen** — standaard ruimt *Mappen opruimen* Downloads, Bureaublad en
Documenten op. Bij Instellingen → *Opruimen & check-up* vink je ook Afbeeldingen, Muziek
en Films aan (of zet je mappen uit). De eerste keer vraagt macOS om toegang tot die map;
geweigerd? Dan zegt de coach eerlijk dat hij er niet in mag en wijst hij naar Privacy en
beveiliging → Bestanden en mappen. Verborgen bestanden, submappen, `.download`-resten en
bestanden die nog geen 5 seconden oud zijn blijven staan; naamconflicten worden ` 2`, ` 3`, …

**Apps en websites tegenhouden tijdens focus** — zolang er een sessie loopt, sluit de coach
elke aangevinkte app meteen weer af zodra hij opstart en klapt hij tabbladen van
aangevinkte websites dicht. Is dat het laatste tabblad van een venster, dan maakt hij dat
tabblad leeg (`about:blank`) in plaats van het venster te sluiten: zo lijkt het niet of je
browser zelf tegengehouden wordt. Melding met geluid ("TEGENGEHOUDEN" of "WEBSITE DICHT"), de
coach zegt er iets van, en de teller *tegengehouden* loopt op in het dashboard. Zo voelt een
blokkade als een blokkade en niet als een hint. De coach sluit de app zelf: hij vraagt eerst
netjes of hij dicht mag (`terminate`), en weigert of blijft de app hangen (Edge en Chrome
negeren zo'n verzoek graag tijdens het opstarten), dan forceert hij hem na 1,5 seconde
(`forceTerminate`). Het is dus niet aan de app om te bepalen of hij dichtgaat. Aan- en
uitvinken doe je bij **Instellingen
→ Tegenhouden tijdens focus**: links de apps (Chrome, Safari, Edge, Brave, Firefox, Steam,
Epic Games, Discord, Twitch, WeChat, Netflix), rechts de websites (youtube.com, netflix.com,
twitch.tv, instagram.com, tiktok.com, x.com, reddit.com). Edge staat er als vinkje bij, maar
staat niet standaard aangevinkt (en oude instellingen krijgen hem eenmalig uitgevinkt); vink
je hem zelf aan, dan houdt de coach hem wel tegen. Daaronder zet je met het veld
*App-ID* of *Website-URL* zelf iets bij: `com.google.Chrome` (of gewoon `Chrome`, of de
naam van een app uit je Programmamap zoals `Slack`) links,
`youtube.com` of `https://www.youtube.com/watch?v=...` rechts, dan op **+** (of Enter). Wat
je aanvinkt is meteen wat de coach tegenhoudt; uitgevinkt laat hij staan. Dat geldt ook in
Instellingen: aanvinken of uitvinken werkt daar meteen, ook zonder op OPSLAAN te drukken.

Websites dichtklappen werkt via AppleScript in Safari, Chrome, Edge en Brave en vraagt
eenmalig toestemming onder Privacy en beveiliging → Automatisering (dezelfde als
*Tabbladen tellen*). Firefox heeft geen AppleScript-woordenboek en doet dus niet mee.
De coach kijkt elke 6 seconden of er zo'n tabblad openstaat, alleen tijdens een sessie.

Eerlijk over de grens: macOS heeft geen publieke API om een app of website te verbieden.
De coach sluit een app bij elke start (met 8 seconden wachttijd per app zodat hij niet in
een lus belandt): netjes vragen, en forceert hij na 1,5 seconde zelf als de app nog draait.
Hij sluit een tabblad (of maakt het laatste tabblad leeg, zodat je browservenster blijft
staan) in plaats van de site te blokkeren. Wil je het echt
hard dichttimmeren, dan heb je Screen Time of een MDM-profiel nodig.

**Waarschuwingen met geluid** — een pixel-bord rechtsboven plus systeemgeluid bij:
te lang in een afleidende app tijdens een sessie, batterij onder de 20%, en te lang
doorwerken zonder pauze (standaard 45 minuten). Alle drempels staan in Instellingen.

---

## Mappenstructuur

```
MacBook-Coach/
├── Package.swift                    # Swift Package (executable, macOS 13+)
├── LICENSE                          # MIT
├── .github/workflows/ci.yml         # bouwen + --selftest bij elke push en pull request
├── Scripts/
│   ├── build.sh                     # bouwt build/MacBook Coach.app (+ install.json)
│   ├── run.sh                       # bouwen + starten
│   ├── install.sh                   # bouwen + naar /Applications
│   ├── make-icon.sh                 # tekent het app-icoon (Resources/AppIcon.icns)
│   └── make-installer.sh            # maakt de installer in dist/ (staat niet in git)
├── dist/                            # gemaakt door make-installer.sh, niet in git
│   ├── MacBook Coach installeren.command   # ← dit download je (ook aan de release)
│   └── MacBook Coach.zip                   # bron, voor ontwikkelen
├── Resources/
│   ├── Info.plist                   # LSUIElement, bundle-id, AppleEvents-omschrijving
│   └── Sprites/LEESMIJ.txt          # uitleg sprite-namen (en plek voor eigen art)
├── Sources/MacBookCoach/
│   ├── main.swift                   # start de app; ook --selftest, --uitest, --dump-sprites
│   ├── AppDelegate.swift
│   ├── Models/
│   │   ├── CoachState.swift         # de vijf standen
│   │   ├── AppTheme.swift           # Pixel of Liquid Glass
│   │   ├── AppLanguage.swift         # Nederlands, English, Deutsch
│   │   ├── Settings.swift           # alle instellingen (settings.json)
│   │   ├── TodayStats.swift         # cijfers van vandaag (stats.json)
│   │   ├── TodayTodos.swift         # de daglijst
│   │   └── PlannedMessages.swift    # geplande appjes (messages.json)
│   ├── Core/
│   │   ├── Paths.swift              # App Support-map, sprites-map, home-mappen (Downloads, Documenten, …)
│   │   ├── CoachEngine.swift        # status, Pomodoro, doel, productiviteit
│   │   ├── CoachLines.swift         # alle coach-opmerkingen (Nederlands, Engels, Duits)
│   │   ├── Language.swift            # vertalingen: L.t("...") en L.f("...%d...", 25)
│   │   ├── TodoImport.swift         # huiswerktekst (Magister) → taken op de lijst
│   │   ├── InstallInfo.swift        # install.json: waar de bron staat
│   │   ├── BlockRules.swift          # wat je tegenhoudt: domeinen uit URL's, apps
│   │   ├── UpdateService.swift      # is de bron nieuwer dan de app?
│   │   └── SelfUpdater.swift        # bijwerken: bouwen, vervangen, herstarten
│   ├── Actions/
│   │   ├── CoachAction.swift        # protocol + register + "doel instellen"
│   │   ├── FocusModeAction.swift
│   │   ├── TidyFoldersAction.swift
│   │   ├── CleanClipboardAction.swift
│   │   ├── CheckupAction.swift
│   │   ├── SetGoalAction.swift
│   │   ├── WhatsAppAction.swift       # appje plannen (WhatsApp)
│   │   ├── OpenThingAction.swift      # app, map of website openen
│   │   └── CloseAppsAction.swift      # andere apps sluiten
│   ├── Services/
│   │   ├── TidyService.swift        # sorteren in submappen
│   │   ├── ClipboardService.swift   # tekst schoonmaken
│   │   ├── BatteryReader.swift      # IOKit, met pmset als terugval
│   │   ├── MemoryReader.swift       # vrij geheugen
│   │   ├── ProcessMemory.swift      # zwaarste apps
│   │   ├── BrowserTabs.swift        # tabbladen tellen en dichtklappen via AppleScript
│   │   ├── DoNotDisturb.swift       # Niet Storen (Shortcut of klassiek)
│   │   ├── MagisterService.swift    # inloggen + huiswerk voor morgen ophalen
│   │   ├── AppCloser.swift          # een app zelf afsluiten (vragen, anders forceren)
│   │   ├── WhatsApp.swift           # nummer opschonen + WhatsApp-link + openen
│   │   ├── ContactsLookup.swift     # telefoonnummer van een contact op naam zoeken
│   │   ├── OpenThing.swift           # app, map of website: wat er open moet
│   │   └── Shell.swift
│   ├── Watchers/
│   │   ├── TriggerCenter.swift      # afleiding, batterij, te lang werken
│   │   └── FocusBlocker.swift       # houdt apps tegen tijdens een sessie
│   ├── Sprites/
│   │   ├── BuiltinSprites.swift     # de ingebouwde pixel-coach (18x18 rasters)
│   │   └── SpriteLibrary.swift      # eigen PNG's zoeken + scherp schalen
│   ├── UI/
│   │   ├── ThemeLibrary.swift       # kiest het dashboard bij het thema
│   │   ├── GlassDashboard.swift     # het Liquid Glass-dashboard (SwiftUI)
│   │   ├── GlassDashboardController.swift  # dat dashboard als AppKit-paneel
│   │   ├── GlassSettings.swift      # het Liquid Glass-instellingenvenster (SwiftUI)
│   │   ├── PixelKit.swift           # kleuren, fonts, PixelButton, PixelProgressBar
│   │   ├── StatusItemController.swift  # menubalk-icoon, menu, bedrading
│   │   ├── CoachPanelController.swift  # het dashboard als los paneel
│   │   ├── DashboardViewController.swift
│   │   ├── TodayListView.swift      # de daglijst met taken en tijden
│   │   ├── BlockListEditor.swift     # vinkjes in Instellingen: apps en websites
│   │   ├── RoamingCoach.swift       # de coach die over je scherm loopt
│   │   ├── SettingsWindowController.swift
│   │   └── CoachAlert.swift         # melding met geluid
│   ├── SelfTest.swift               # `--selftest` + `--dump-sprites` + `--dump-updater`
│   └── UITest.swift                 # `--uitest`: schermen naar PNG
├── docs/
│   ├── sprites.png                  # controleblad van de ingebouwde sprites
│   ├── dashboard.png                # dashboard, gerenderd met --uitest
│   └── melding.png                  # melding met geluid
└── build/MacBook Coach.app          # resultaat van Scripts/build.sh
```

Gebruikersdata staat in `~/Library/Application Support/MacBookCoach/`
(`settings.json`, `stats.json`, `todos.json`, `messages.json`, `install.json` en de map `Sprites/`).

---

## De coach: sprite-sheet en eigen plaatjes

De coach is de cartoon-trainer uit de sprite-sheet (pet, rood trainingspak, fluitje):
`idle.png` (stopwatch), `focus.png` (duim op), `alarm.png` (schreeuwt), `pause.png`
(koffie), `good.png` (klembord), `hero.png` (groot) en `tweet.png` (met het fluitje,
voor een alarm-melding). Ze staan in `Resources/Sprites/` en worden door
`Scripts/build.sh` in de app-bundel gezet.

Wisselen of zelf maken, in deze volgorde:

1. `~/Library/Application Support/MacBookCoach/Sprites/` — wint altijd, geen rebuild nodig
2. `Resources/Sprites/` in het project — wordt meegebundeld door `Scripts/build.sh`

Bestandsnamen: `idle.png`, `focus.png`, `alarm.png`, `pause.png`, `good.png`,
optioneel `hero.png` en `tweet.png`. **Staand** mag (bijv. 165x240), transparante
achtergrond; `@2x`-varianten ook. De coach wordt op hoogte geschaald: 92 punten in
het dashboard (daar kijkt hij een beetje rond), 104 punten als hij over je scherm loopt
(hij wiebelt om zijn voeten en doet een stap-bounce) en 84 punten in een melding.
Voor de menubalk (18x18) maakt de app uit je plaatje een vierkant hoofd; de
ingebakken hoofden heten `idle-hoofd.png`, `focus-hoofd.png`, enzovoort.

De oude 18x18 pixel-coach blijft als terugval bestaan, als tekst-raster in
`Sprites/BuiltinSprites.swift` (`"..krrwwwwwwwwrrk.."`, één teken per pixel,
`.` = transparant). De legenda met kleurcodes staat bovenin dat bestand.

Na toevoegen: menu → **Sprites herladen**.

---

## Zelf dingen toevoegen

**Een coach-opmerking** — `Core/CoachLines.swift`, één regel in de juiste lijst:

```swift
private static let focus = [
    "Focus. Geen tabbladen, geen smoesjes.",
    "Je karma betaalt geen rekeningen. Werk."   // ← nieuw
]
```

Er zijn lijsten per stand (`idle`, `focus`, `alarm`, `pause`, `good`) en een `events`-woordenboek
voor momenten (sessie start/klaar, pauze, taak klaar, afleiding, batterij, te lang werken,
opruimen, klembord, check-up, doel).

**Een 1-klik actie** — maak een bestand in `Actions/` dat `CoachAction` volgt en zet hem in
`CoachActions.all`; menu, uitvoering en melding regelen zichzelf:

```swift
struct OpenTodayNoteAction: CoachAction {
    let id = "note"
    let menuTitle = "Notitie van vandaag openen"
    let detail = "Opent je dagnotitie in TextEdit"

    func perform(_ engine: CoachEngine) -> ActionOutcome {
        let url = Paths.desktop.appendingPathComponent("notitie.txt")
        NSWorkspace.shared.open(url)
        return ActionOutcome(title: "NOTITIE", message: "Open. Schrijven nu.")
    }
}
```

```swift
static let all: [CoachAction] = [
    FocusModeAction(), TidyFoldersAction(), CleanClipboardAction(),
    CheckupAction(), SetGoalAction(), OpenTodayNoteAction()   // ← nieuw
]
```

Daarna `./Scripts/build.sh` (of `./Scripts/run.sh`).

**Standaardwaarden en drempels** — `Models/Settings.swift` (de waarden in de `init()` zijn de
defaults; bestaande `settings.json` blijft leidend).

**Nieuwe stand** — voeg een case toe aan `CoachState`, een sprite-bestand met die naam, een
kleur in `CoachPalette.accent(for:)` en een lijst in `CoachLines`. De rest volgt het enum.

**Een derde thema** — voeg een case toe aan `AppTheme`, geef die een `title` en `subtitle`, en
laat `ThemeLibrary.makeViewController(engine:)` er een viewcontroller voor teruggeven. Zolang
die `DashboardPresenting` volgt (verversen, breedte, `onOpenSettings`) werkt het paneel ermee:
het menu en de instellingen zetten de nieuwe keuze er vanzelf bij.

**Een knop of kaart in het glass-dashboard** — `GlassDashboard.swift` is gewone SwiftUI. Kaarten
gebruiken `glassCard { … }`, knoppen `GlassButton(prominent:nativeGlass:)`: op macOS 26 wordt dat
`.glass`/`.glassProminent` (echt Liquid Glass), daaronder valt het terug op `.bordered` en
`.borderedProminent`. Met *Systeeminstellingen → Toegankelijkheid → Beeld → Transparantie
verminderen* slaat het dashboard het materiaal over en wordt het ondoorzichtig; dat is met
`@Environment(\.accessibilityReduceTransparency)` geregeld.

---

## Ontwikkelen en controleren

```bash
swift build                                  # compileren
./Scripts/build.sh debug                     # snelle debug-bundel
swift build -c release && .build/release/MacBookCoach --selftest
```

Er zitten drie hulpvlaggen in de binary:

| Vlag | Wat het doet |
| --- | --- |
| `--selftest` | Test de logica zonder scherm: klembord opschonen, opruimlogica (in een tijdelijke map), sprite-rasters, settings-roundtrip, tijdnotatie, daglijst (tijden lezen, sorteren, nieuwe dag), blokkade (apps, domeinen uit URL's, AppleScript-bron), coachteksten. |
| `--uitest [map]` | Rendert dashboard en instellingen naar PNG's, zonder de app te starten. |
| `--dump-sprites [map]` | Schrijft een controleblad van de ingebouwde sprites. |
| `--dump-updater [map]` | Schrijft het bijwerkscript naar een bestand, om het los te testen. |
| `--glas [map]` | Rendert het Liquid Glass-paneel naar een PNG. Dit start een echt paneel met een draaiende run loop — een losse SwiftUI-view krijgt zonder run loop nooit een layout-pass, dus zo zie je wat de gebruiker ziet. |

`--selftest` eindigt met exitcode 1 als er iets mis is, dus hij kan in een CI-stap.
[`.github/workflows/ci.yml`](.github/workflows/ci.yml) doet precies dat bij elke push naar
`main` en elke pull request: `swift build -c release`, `--selftest` en `./Scripts/build.sh release`.

---

## Hoe het werkt (kort)

- `CoachEngine` is de enige bron van waarheid: stand, fase (`idle`/`working`/`breaking`),
  resterende seconden, cijfers van vandaag, doel. Eén timer van 1 seconde tikt; elke
  verandering gaat via `onChange` naar de menubalk en (als hij open is) het dashboard.
- Standen zijn afgeleid, niet los ingesteld: lopende sessie → `focus`, pauze → `pause`,
  een melding → tijdelijk `alarm`/`good` (met vervaltijd), anders `idle`.
- `TriggerCenter` kijkt elke 2 seconden naar de voorste app (afleiding), telt doorwerktijd en
  checkt elke minuut de batterij. Elke waarschuwing gaat maximaal één keer per episode af.
- `TidyService` slaat verborgen bestanden, mappen, `.download`-resten en bestanden die jonger
  zijn dan 5 seconden over (anders verplaats je een download die nog loopt), en lost
  naamconflicten op met ` 2`, ` 3`, …
- Sprites worden met `interpolation = .none` geschaald, dus harde pixels in plaats van blur.

## Icoon

![App-icoon](docs/app-icoon.png)

Het app-icoon is een donkerblauwe macOS-tegel (824 van 1024 punten, zoals Apple's raster)
met het coach-gezicht uit `focus-hoofd.png`, in tien maten van 16 tot 1024 pixels. Het staat
in `Resources/AppIcon.icns` en gaat mee de app-bundel in (`CFBundleIconFile` in `Info.plist`).

Andere of nieuwe coach-art? Genereer het opnieuw:

```bash
./Scripts/make-icon.sh        # tekent de tien maten en schrijft Resources/AppIcon.icns
./Scripts/build.sh release    # daarna bouwen, dan zit het icoon in de app
```

Het script zet de losse maten ook in `Assets/AppIcon.iconset/`, zodat je ze los kunt bekijken.
Let op: Finder en de Dock houden het icoon vast in hun cache; zie je het oude, dan verdwijnt dat
vanzelf na een paar seconden, en anders met `killall Finder` en `killall Dock`.

---

## Licentie

[MIT](LICENSE) — © 2026 LeonardRan. Gebruik het, pas het aan en geef het door, ook in je
eigen projecten; alleen de licentie-tekst moet mee.
