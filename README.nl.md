<p align="center">
  <img src="docs/images/icon.png" width="128" alt="SMC Fan-icoon">
</p>

<h1 align="center">SMC Fan</h1>

<p align="center">
  <b>Fanregeling, temperaturen, stroomverbruik en een stresstest voor Apple Silicon MacBooks — gewoon in je menubalk.</b><br>
  Lichtgewicht, open source, geschreven in C en SwiftUI.
</p>

<p align="center">
  <a href="README.md">🇬🇧 English</a> · 🇳🇱 Nederlands
</p>

<p align="center">
  <img src="docs/images/nl/dashboard.jpg" width="760" alt="SMC Fan-dashboard"><br>
  <sub>De beelden zijn gemaakt met voorbeeldwaarden; de resultaten van de stresstest zijn echte metingen op een 14" M5 Max.</sub>
</p>

---

macOS houdt de fans van een MacBook Pro zo lang mogelijk stil en laat de chip eerst warm worden. Prima als standaard, maar bij langdurige belasting (renderen, exporteren, compileren, lokale AI-modellen) gaat de chip throttlen voordat de fans echt opspinnen. Met **SMC Fan** bepaal je zelf wanneer de fans het overnemen en hoe hard ze draaien, zie je wat je Mac doet, en meet je wat het oplevert.

Het begon met een simpele vraag — *"waarom $10 betalen voor een fan-app als we er zelf een kunnen bouwen?"* — en groeide uit tot een compleet, gratis alternatief.

## Inhoud

- [Functies](#functies)
- [Geschikt voor](#geschikt-voor)
- [Installeren](#installeren)
- [SMC Fan gebruiken](#smc-fan-gebruiken)
- [Hoe het werkt](#hoe-het-werkt)
- [Command-line tool](#command-line-tool)
- [Verbruik](#verbruik)
- [Bestanden op je Mac](#bestanden-op-je-mac)
- [Verwijderen](#verwijderen)
- [Veiligheid](#veiligheid)
- [Problemen en vragen](#problemen-en-vragen)
- [Meedoen](#meedoen)

## Functies

**In één oogopslag**
- **Een kaart die de kleur van de hitte aanneemt**: blauw als het koel is, oranje als het warm wordt, rood als het heet is. De golvende balk erop is de fansnelheid, en de profielen zijn knoppen eronder.
- Dezelfde kaart staat in het **menubalkpaneel** en in het **dashboard**, met vijf tabbladen: Overzicht, Activiteit, Fans, Test en Instellingen.
- **Liquid Glass** vanaf macOS 26, in licht en donker.

**Fanregeling**
- **Vijf profielen**: *macOS* (Apple's eigen regeling), *Gebalanceerd*, *Prestatie*, *Maximaal* en *Aangepast*.
- **Eigen curve** met overnamedrempel en drie punten, live in een grafiek.
- **Hysterese en demping**: SMC Fan neemt over bij de drempel en geeft de fans 5 °C lager terug aan macOS, op basis van een afgevlakte temperatuur. Zo pompen de fans niet op en neer.
- **Soepel afbouwen**: na een piek zakken de fans geleidelijk naar het minimum in plaats van te blijven hangen.
- **Bestand tegen slaapstand en herstarts**: instellingen worden elke ronde opnieuw gezet, en de fans gaan altijd terug naar macOS als de dienst stopt.

**Monitoring**
- **Belasting per kern**, gegroepeerd per type en cluster — Super-, prestatie- en efficiëntiekernen, wat je chip ook heeft — plus GPU-gebruik en een grafiek van de belasting. De indeling komt rechtstreeks van macOS, dus het past op elke M-chip, van M1 tot Ultra.
- **Activiteit**: van welke apps en processen de belasting komt — CPU per app (helpers onder hun app gegroepeerd, zoals in Activiteitenweergave), het stroomverbruik per app, en welke apps nu de GPU gebruiken.
- CPU- en GPU-temperaturen (heetste en gemiddelde over ~100 sensoren op de chip), beide fans, en 5 minuten geschiedenis in grafieken.
- **Stroom**: totaal systeemverbruik, wat de adapter levert, het adaptervermogen, batterijpercentage en laad- of ontlaadvermogen.
- **Waarschuwing bij een tekort**: een ⚡︎⚠︎-icoon plus het tekort (bijv. `−16 W`) in de menubalk als je Mac meer trekt dan de adapter kan leveren.

**Menubalk**
- Kies wat er naast het icoon staat: temperatuur, fansnelheid, CPU- en GPU-belasting, **minigrafieken van CPU en GPU**, profiel-icoon, stroomverbruik, laden/ontladen en batterijpercentage, bijvoorbeeld `48° · 2,4k rpm · CPU 23% · 15 W · AC`.
- Een compact paneel met temperaturen, belasting per kern, fans, stroom en een profielkeuze met één klik.

**Stresstest & benchmark**
- Belast de CPU (alle cores), de GPU (Metal compute) of beide, 1, 3 of 10 minuten of tot je stopt.
- Live CPU-score (GFLOPS) en GPU-score (TFLOPS), temperatuur, fansnelheid en verbruik.
- Resultaten met **thermal throttling**: hoeveel lager de score aan het eind was. Draai dezelfde test met verschillende profielen om te zien wat je fan-instellingen waard zijn.

**Licht en onopvallend**
- Ongeveer **1% CPU en 40 MB** in de menubalk; de achtergronddienst gebruikt **~0,2% CPU en minder dan 2 MB**.
- In het **Engels, Nederlands, Duits, Frans en Spaans**, volgens de taal van macOS. De laatste drie zijn nog niet nagekeken door iemand die de taal van huis uit spreekt.
- Een command-line tool (`smcfan`) voor status, scripts en hardware-rapporten.

## Geschikt voor

| Mac | Status |
|---|---|
| MacBook Pro 14" M5 Max (Mac17,7) | ✅ Ontwikkeld en getest op deze machine |
| Andere MacBook Pro's met M5-chip | 🟢 Werkt naar verwachting (zelfde `F*md`-fansleutels) |
| MacBook Pro's met M1 – M4 | 🟡 Experimenteel: gebruikt de oudere `F*Md`-sleutel en de `Ftst`-ontgrendeling; [stuur een hardware-rapport](https://github.com/joellopulalan-coder/SMC/issues/new?template=hardware_report.yml) |
| MacBook Air (geen fans) | 🔵 Alleen monitoring, stroom en stresstest |
| Intel-Macs | ❌ Niet ondersteund |

Vereist **macOS 15 Sequoia of nieuwer** en een Mac met **Apple Silicon**. Voor het glazen uiterlijk is macOS 26 of nieuwer nodig; op macOS 15 krijg je een gewoon doorschijnend materiaal.

## Installeren

### Downloaden

1. Download `SMC-Fan-<versie>.zip` van de [nieuwste release](https://github.com/joellopulalan-coder/SMC/releases/latest) en pak het uit.
2. Zet **SMC Fan.app** in je map **Apps**.
3. Open de app. Omdat hij niet door Apple genotariseerd is (daarvoor is een betaald ontwikkelaarsaccount nodig), blokkeert macOS de eerste keer:
   - ga naar **Systeeminstellingen → Privacy en beveiliging**, scroll naar beneden en klik op **Open toch**, of
   - voer dit één keer uit in Terminal:
     ```bash
     xattr -dr com.apple.quarantine "/Applications/SMC Fan.app"
     ```
4. Klik in het dashboard op **Installeren** en voer je wachtwoord in. Dit installeert de achtergronddienst die de fans aanstuurt. Zonder die dienst kan SMC Fan alleen meekijken.
5. Optioneel: zet **SMC Fan openen bij inloggen** aan bij **Instellingen** in het dashboard.

**Bijwerken**: vervang de app door de nieuwe versie en open hem. Staat er daarna **Bijwerken** in het dashboard, klik daar dan één keer op, zodat ook de achtergronddienst de nieuwe versie krijgt.

Wil je horen dat er een nieuwe versie is, zet dan **Automatisch op updates controleren** aan bij **Instellingen**, of klik daar op **Nu controleren**. Standaard staat dit uit. De app meldt alleen dat er een nieuwe versie is; downloaden doe je zelf.

Bij elke release staat een SHA-256-checksum. Controleer je download met `shasum -a 256 SMC-Fan-*.zip`.

### Zelf bouwen

Je hebt alleen Apple's Command Line Tools nodig.

```bash
xcode-select --install
```
```bash
git clone https://github.com/joellopulalan-coder/SMC.git && cd SMC
```
```bash
./build.sh install
```

Dit bouwt `build/SMC Fan.app` en de tool `build/smcfan`, en kopieert de app naar `/Applications`. Voor het glazen uiterlijk heb je de macOS 26-SDK of nieuwer nodig; met een oudere bouwt de app ook, maar zonder glas.

## SMC Fan gebruiken

Klik op het icoon in de menubalk voor het paneel, en op **Dashboard openen** voor de rest:

| Tabblad | Wat je er vindt |
|---|---|
| **Overzicht** | de hoofdkaart, belasting per kern, temperaturen, fansnelheid en stroom |
| **Activiteit** | van welke apps de belasting komt |
| **Fans** | de profielen en de fancurve |
| **Test** | de stresstest en de resultaten |
| **Instellingen** | wat er in de menubalk staat, de achtergronddienst, openen bij inloggen en controleren op updates |

### Profielen

| Profiel | Neemt over vanaf | Curve | Terug naar macOS onder |
|---|---|---|---|
| **macOS** | nooit | Apple's eigen regeling | — |
| **Gebalanceerd** | 65 °C | 30% → 60% bij 75 °C → 100% bij 85 °C | 60 °C |
| **Prestatie** | 55 °C | 40% → 70% bij 65 °C → 100% bij 75 °C | 50 °C |
| **Maximaal** | altijd | beide fans vol | — |
| **Aangepast** | zelf te kiezen (45–85 °C) | drie eigen punten | drempel − 5 °C |

De percentages liggen tussen het minimum- en maximumtoerental van de fan (bij de M5 Max 2.317–7.826 rpm). De gebruikte temperatuur is de heetste CPU- of GPU-sensor, afgevlakt over een paar seconden.

Bij het afkoelen zakken de fans tussen de overnamedrempel en de terugvalgrens geleidelijk naar hun minimum (de stippellijn in de curve). Onder de terugvalgrens neemt macOS het weer over. Kies **Aangepast** om de drempel en de drie punten zelf in te stellen, met schuifjes op het tabblad **Fans**.

<p align="center"><img src="docs/images/nl/profile.jpg" width="760" alt="Het tabblad Fans met de fancurve"></p>

### Belasting

De kaart **Belasting** in het Overzicht toont één balkje per CPU-kern, gegroepeerd per type en daarbinnen per cluster. Houd de muis op een balkje voor het kernnummer en de belasting. Daaronder staan het gebruik van de GPU (het deel van de tijd dat hij werk had, niet hoeveel van zijn vermogen wordt gebruikt) en een grafiek per kerntype.

<p align="center"><img src="docs/images/nl/load.jpg" width="760" alt="Belasting per kern"></p>

| Chip | Kerntypen (snelste eerst) |
|---|---|
| M1 – M4 (Pro / Max / Ultra) | Prestatie · Efficiëntie |
| M5 | Super · Prestatie (de 14" M5 Max: 6 Super + 12 Prestatie in twee clusters, geen efficiëntiekernen) |

De indeling komt van macOS zelf, dus nieuwe chips werken zonder update.

### Activiteit

<p align="center"><img src="docs/images/nl/activity.jpg" width="760" alt="Activiteitenlijst met voorbeeldwaarden"></p>

- **CPU**: 100% is één volledige kern, net als in Activiteitenweergave. Hulpprocessen tellen mee bij hun app, en kopieën van hetzelfde programma vormen één regel.
- **Stroom**: de energie die macOS aan elk proces toeschrijft.
- **GPU** markeert apps die de afgelopen seconden werk naar de GPU stuurden. Een betrouwbaar percentage per app geeft macOS niet, dus je ziet *wie* de GPU gebruikt, niet *hoeveel*.
- **Overige systeemprocessen**: zonder root mag een app alleen processen van de eigen gebruiker inzien. De rest staat er als één totaal.

De lijst wordt alleen gemeten zolang het dashboard zichtbaar is.

### Menubalk

<p align="center">
  <img src="docs/images/nl/menu-cool.jpg" width="250" alt="Menubalkpaneel, koel">
  <img src="docs/images/nl/menu-warm.jpg" width="250" alt="Menubalkpaneel, warm">
  <img src="docs/images/nl/menu-hot.jpg" width="250" alt="Menubalkpaneel tijdens een stresstest">
</p>

De hoofdkaart is blauw onder 60 °C, oranje vanaf 60 °C en rood vanaf 80 °C, op basis van de heetste CPU- of GPU-sensor. De balk loopt van stilstand tot het hoogste toerental.

Wat er naast het icoon staat, kies je bij **Dashboard → Instellingen**. Het icoon zelf vertelt ook iets:

<p align="center"><img src="docs/images/nl/settings.jpg" width="760" alt="Het tabblad Instellingen"></p>

| Icoon | Betekenis |
|---|---|
| fan (omlijnd) | macOS regelt de fans |
| fan (gevuld) | SMC Fan regelt de fans |
| fan + staafjes | minigrafiek van de CPU- en/of GPU-belasting van ongeveer de laatste minuut |
| profiel-icoon | je hebt gekozen om het actieve profiel te tonen |
| 🔥 vlam | er loopt een stresstest |
| ⚡︎⚠︎ bliksem met waarschuwing | de adapter levert te weinig en de batterij springt bij |

### Waarschuwing bij een tekort

Zit de stekker erin, maar ontlaadt de batterij *en* trekt de Mac meer dan de adapter levert, dan toont SMC Fan het tekort. Op een 14" M5 Max met de 90 W-adapter gebeurt dat als CPU en GPU allebei vol belast zijn (~100 W). Korte pieken tellen niet mee: de waarschuwing komt na twee metingen achter elkaar, en verdwijnt na twee normale.

### Stresstest

Kies CPU, GPU of beide en een duur, en klik op **Start test**. De laatste 10 resultaten blijven bewaard.

<p align="center"><img src="docs/images/nl/stress.jpg" width="760" alt="Resultaten van de stresstest"></p>

- **Score**: het gemiddelde in seconde 3–10 van de test.
- **Percentage**: hoeveel lager de score was in de laatste 20% van de test. Dat is thermal throttling.
- **Tekort**: het grootste tekort van de adapter tijdens de test.

De scores zijn bedoeld om tests op dezelfde Mac te vergelijken, niet met andere benchmarks.

## Hoe het werkt

Fans aansturen vereist root-rechten, maar een menubalk-app hoort niet als root te draaien. Daarom bestaat SMC Fan uit twee delen:

- **De app** leest de sensoren direct uit de SMC (lezen mag zonder speciale rechten), tekent de interface en schrijft je profiel naar een klein tekstbestand.
- **De dienst** (`smcfand`) draait als root via launchd. Elke 2 seconden leest hij de temperaturen, vlakt ze af, beslist of hij overneemt, en zet de fanmodus (`F*md`) en het doeltoerental (`F*Tg`).

Meer details staan (in het Engels) in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) en [docs/SMC.md](docs/SMC.md).

## Command-line tool

`smcfan` is hetzelfde programma als de dienst. Na het bouwen staat het in `build/smcfan`; de geïnstalleerde kopie is `/Library/PrivilegedHelperTools/smcfand`.

```text
smcfan status               temperaturen en fans (zonder root)
smcfan keys [begin]         leesbare SMC-sleutels, bijv. "smcfan keys F" voor alle fansleutels
sudo smcfan run             de curve Gebalanceerd op de voorgrond; Ctrl-C geeft de fans terug
sudo smcfan daemon <config> wat de achtergronddienst draait
sudo smcfan auto            geef de fans direct terug aan macOS
smcfan version
```

Stop de achtergronddienst voordat je `run` gebruikt; er kan er maar één tegelijk draaien.

## Verbruik

Gemeten op een 14" M5 Max met macOS 27 en een extern 6K-scherm:

| | CPU | Geheugen |
|---|---|---|
| App, alleen menubalk (alle opties en beide minigrafieken aan) | ~0,8% | ~40 MB |
| App, dashboard open | ~2,5% | ~55 MB |
| Achtergronddienst | ~0,2% | < 2 MB |

Het dashboard tekent niets als het dicht of helemaal bedekt is, en met alleen de menubalk zichtbaar meet de app elke 5 seconden in plaats van elke 2.

## Bestanden op je Mac

| Pad | Wat |
|---|---|
| `/Applications/SMC Fan.app` | De app |
| `/Library/PrivilegedHelperTools/smcfand` | De achtergronddienst (root) |
| `/Library/LaunchDaemons/local.smcfan.plist` | Start de dienst bij het opstarten |
| `/Library/Application Support/SMCFan/config` | Het actieve profiel, geschreven door de app |
| `/var/log/smcfan.log` | Log van de dienst |
| `/var/run/smcfan.lock` | Slot zolang de dienst draait |
| `~/Library/Preferences/local.smcfan.app.plist` | Instellingen en testresultaten |

## Verwijderen

1. Open het dashboard, ga naar **Instellingen** en klik op **Verwijderen**. De dienst stopt en de fans gaan terug naar macOS.
2. Sluit SMC Fan en gooi de app in de prullenmand.
3. Optioneel de restjes opruimen:
   ```bash
   sudo rm -rf "/Library/Application Support/SMCFan" /var/log/smcfan.log
   ```
   ```bash
   defaults delete local.smcfan.app
   ```

Is de app al weg, verwijder de dienst dan met de hand:

```bash
sudo launchctl bootout system/local.smcfan; sudo rm -f /Library/LaunchDaemons/local.smcfan.plist /Library/PrivilegedHelperTools/smcfand
```

## Veiligheid

- **Geen verbindingen, tenzij jij dat wilt.** Alleen de updatecheck gebruikt internet. Die staat standaard uit en vraagt GitHub hooguit één keer per dag naar het nieuwste versienummer. Geen telemetrie, geen accounts.
- SMC Fan verandert alleen de **fanmodus en het doeltoerental**. Nooit spanningen, stroomlimieten of firmware.
- Apple's eigen thermische beveiliging blijft altijd werken: de chip throttlet en in het uiterste geval schakelt de Mac uit voordat er schade ontstaat.
- De fans gaan **altijd terug naar macOS** als de dienst stopt, wordt verwijderd of herstart.
- Met *Aangepast* kun je lage snelheden kiezen bij hoge temperaturen. Dat is niet schadelijk, maar de chip throttlet dan eerder.
- De dienst draait als root en leest een bestand dat jouw gebruiker mag schrijven. Hij accepteert alleen een paar getallen. Zie [SECURITY.md](SECURITY.md).

Dit project is niet verbonden aan Apple. Gebruik op eigen risico.

## Problemen en vragen

- **macOS zegt dat de app beschadigd is of niet kan worden geopend**: de download is niet genotariseerd. Gebruik **Open toch** bij Systeeminstellingen → Privacy en beveiliging, of `xattr -dr com.apple.quarantine "/Applications/SMC Fan.app"`.
- **"Update beschikbaar voor de achtergronddienst"**: je hebt een nieuwe app-versie; klik op **Bijwerken** en voer je wachtwoord in.
- **De fans blijven hard draaien**: kijk in het log met `tail /var/log/smcfan.log`, of geef de fans direct terug aan macOS met `sudo /Library/PrivilegedHelperTools/smcfand auto`.
- **In het log staat "The SMC refuses writes to the fans"**: jouw Mac gebruikt fansleutels die SMC Fan nog niet kent. Stuur een [hardware-rapport](https://github.com/joellopulalan-coder/SMC/issues/new?template=hardware_report.yml).
- **De fans staan op 0 rpm**: normaal; als de Mac koel is zet macOS de fans helemaal uit.
- **De batterij ontlaadt terwijl de stekker erin zit**: de Mac vraagt meer dan de adapter levert (dan zie je de waarschuwing), of macOS laat de batterij kort meehelpen na een zware taak.
- **Vervangt dit de energiemodus "Hoog vermogen"?** Nee, ze vullen elkaar aan. De energiemodus bepaalt hoeveel vermogen de chip mag gebruiken; SMC Fan bepaalt hoe de fans op de warmte reageren.

## Meedoen

Bijdragen zijn welkom, vooral **hardware-rapporten van andere Macs**, **vertalingen** en bugfixes. Zie [CONTRIBUTING.md](CONTRIBUTING.md).

## Licentie

[Apache License 2.0](LICENSE)
