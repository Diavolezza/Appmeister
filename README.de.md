# Appmeister

[English](README.md)

Native macOS-App, die für alle Apps im Programme-Ordner anzeigt, ob es ein Update gibt. Aus der Liste heraus lässt sich die jeweilige App starten oder die Update-Seite im App Store öffnen. Homebrew-Pakete und viele von Webseiten geladene Apps aktualisiert Appmeister auf Knopfdruck selbst.

![Fenster von Appmeister mit erfundenen Beispiel-Apps, gegliedert in Updates, Homebrew-Pakete und möglicherweise neuere Versionen](docs/appmeister.de.png)

## Installation

Unter [Releases](https://github.com/Diavolezza/Appmeister/releases/latest) die ZIP-Datei laden, entpacken und `Appmeister.app` in den Programme-Ordner ziehen. Die App ist mit einer Developer ID signiert und von Apple beglaubigt. Voraussetzung ist macOS 15 oder neuer.

Oder mit Homebrew:

```bash
brew tap diavolezza/tap
brew trust --cask diavolezza/tap/appmeister
brew install --cask appmeister
```

Homebrew lädt Casks aus fremden Taps erst nach einer Freigabe, daher die Zeile mit `brew trust`.

Damit Homebrew Apps austauschen kann, muss Appmeister in den Systemeinstellungen unter „Datenschutz & Sicherheit“, „App-Verwaltung“ eingeschaltet sein.

## Funktionen

- Scan von Hand oder einmal am Tag ab einer einstellbaren Uhrzeit
- Symbol in der Menüleiste mit der Zahl der Updates, Mitteilung über neue Updates nach dem täglichen Scan
- Symbol im Dock auf Wunsch nur bei offenem Fenster
- Bei Updates stehen die Quelle und die Verlässlichkeit (sicher, wahrscheinlich, unsicher)
- Weichen die Quellen voneinander ab, zeigt ein Klick auf den Pfeil links alle Angaben
- Apps ohne Update-Quelle erscheinen unter „Nicht prüfbar“. Der Eintrag fehlt, solange es keine solchen Apps gibt. „Melden“ öffnet dort ein ausgefülltes GitHub-Formular oder eine Mail
- Eine gemeldete Version lässt sich über das Menü „…“ überspringen, bis die nächste erscheint
- Eine App lässt sich von der Prüfung ausnehmen, solange die installierte Version gleich bleibt
- Veraltete Homebrew-Formeln und Casks aktualisieren, dazu eine Liste aller installierten Pakete
- Apps, die sich mit [Sparkle](https://sparkle-project.org) aktualisieren, direkt aus der Liste aktualisieren. Installiert wird nur eine Version mit gültiger Signatur des Herstellers
- Ein Knopf wie „5 Updates installieren“ installiert nacheinander alles, was Appmeister selbst aktualisieren kann: Homebrew-Pakete, Apps mit Sparkle und zuletzt Appmeister. Laufende Apps werden übersprungen
- Von Webseiten geladene Apps an Homebrew übergeben, sofern Homebrew dieselbe Version hat und die App sich nicht selbst aktualisiert
- Ein Knopf öffnet die Update-Seite im App Store, dort lassen sich alle Store-Apps auf einmal aktualisieren
- Aktualisierte Apps und Homebrew-Pakete verschwinden ohne neuen Scan aus der Liste
- Ein orangener Punkt in der Seitenleiste markiert Listen mit offenen Updates
- „Was ist neu?“ beim Aufklappen eines Updates, sofern App Store, Sparkle oder GitHub Angaben dazu haben
- Neue Versionen von Appmeister erscheinen in derselben Liste. Ein Klick lädt die Version, prüft Signatur und Beglaubigung, tauscht die App aus und startet sie neu. Ist Appmeister über Homebrew installiert, kopiert der Knopf den Befehl für das Terminal
- Fehler und Ideen über das Menü „Hilfe“ melden, auf GitHub oder per Mail
- Statistik der aktualisierten Apps und Homebrew-Pakete nach Woche, Monat, Jahr und insgesamt
- Oberfläche auf Deutsch und Englisch, umschaltbar in den Einstellungen

## Quellen

Antworten mehrere Quellen, gilt die oberste.

| Quelle | Erkennung | Verlässlichkeit |
|---|---|---|
| App Store | Store-Beleg in der App, Abfrage bei Apple und auf der Store-Seite | sicher |
| Homebrew | App liegt im Caskroom, `brew outdated --greedy` | sicher |
| Sparkle | `SUFeedURL`, Vorabversionen nur, wenn selbst eine installiert ist | sicher |
| Electron | `app-update.yml` in der App | sicher |
| GitHub | Eintrag in der Quellenliste | sicher |
| Hersteller | Versionsangabe auf einer Webseite, je App ein Eintrag in der Quellenliste | sicher oder wahrscheinlich |
| Homebrew-Katalog | Kennung und Name im öffentlichen Homebrew-Katalog, auch für Apps ohne Homebrew | wahrscheinlich oder unsicher |

### Quellenliste

Apps ohne eigene Update-Adresse stehen in [`sources.json`](Core/Sources/UpdateCore/Resources/sources.json). Appmeister prüft bei jedem Scan von Hand und sonst höchstens einmal am Tag, ob es in diesem Repository eine neue Liste gibt. Neue Einträge gelten deshalb ohne neue Programmversion. Ist GitHub nicht erreichbar, gilt die mitgelieferte Liste.

Der Schlüssel ist die Kennung der App (`CFBundleIdentifier`). Es gibt drei Arten von Einträgen:

```json
"com.example.page": { "name": "Beispiel", "url": "https://example.com/download", "pattern": "Version ([0-9.]+)", "link": "https://example.com" },
"com.example.feed": { "name": "Beispiel", "feed": "https://example.com/appcast.xml" },
"com.example.repo": { "name": "Beispiel", "github": "owner/repo" }
```

Die erste Klammer in `pattern` enthält die Version. `confidence` (`high`, `medium`, `low`) und `note` (Texte für `de` und `en`) sind freiwillig. Alle Adressen brauchen `https`. Vorschläge sind als [Meldung](https://github.com/Diavolezza/Appmeister/issues/new?template=app.yml) oder Pull Request willkommen.

### Datenverkehr

- Die Quellenliste (gut 1 KB) wird bei einem Scan von Hand und sonst höchstens einmal am Tag abgefragt, der Homebrew-Katalog (gut 2 MB) höchstens einmal in der Stunde bei einem Scan. Beide werden nur geladen, wenn sie sich geändert haben. Die Angaben unter „Was ist neu?“ werden erst beim Aufklappen geladen.
- Zwischen den Scans werden nur Apps geprüft, deren Version sich geändert hat. Änderungen im Programme-Ordner meldet macOS.
- Appmeister hat keinen eigenen Server und überträgt keine Liste der installierten Apps. Apple und die Hersteller bekommen Anfragen zu den einzelnen Apps.

## Grenzen

- Meldet nur der Homebrew-Katalog eine neuere Version, steht die App bei den Updates im Abschnitt „Möglicherweise neuer“ und zählt nicht als Update. Ist sie nach sieben Tagen noch nicht aktuell, zählt sie mit. Manche Hersteller verteilen neue Versionen erst nach und nach. „Version überspringen“ blendet eine App dort aus, bis eine andere Version gemeldet wird. Dort stehen auch Hinweise auf eigenständige Nachfolger wie SilentKnight 3.
- Der Homebrew-Katalog ist manchmal älter als die installierte Version. Die App meldet dann kein Update. In der Liste steht „Bitte gelegentlich in der App nachsehen“.
- Für Keynote, Numbers und Pages bis Version 14 zeigt die App die neuen Store-Apps an, weil die alten nicht mehr im Store stehen. Ist die neue App schon installiert, gilt die alte nicht mehr als Update.
- Safari wird mit macOS aktualisiert und nicht geprüft.
- Der tägliche Scan braucht die laufende App. In den Einstellungen gibt es dafür „Beim Anmelden starten“.
- Ohne Internet bleibt das vorige Ergebnis stehen. Der tägliche Scan wird dann alle 30 Minuten wiederholt.
- `brew outdated` frischt bei Bedarf den Paketindex von Homebrew auf. Pakete ändert die App nur auf Knopfdruck.
- Apple bietet keine Schnittstelle, um Updates aus dem App Store zu starten. Deshalb öffnet die App nur die Seite.
- Casks, die ein Administratorpasswort brauchen, lassen sich nur im Terminal aktualisieren. Den Befehl kopiert die App.
- Eine laufende App aktualisiert Appmeister nicht, sie muss vorher beendet werden. Kostenpflichtige neue Hauptversionen, Installationspakete und Apps, für die das Mac-Passwort nötig wäre, lassen sich nur in der App selbst aktualisieren.
- Bei Webex, Discord und Creative Cloud steht im Programme-Ordner nach einem Update oft noch die alte Versionsnummer. Die App ermittelt deshalb die laufende Version.

## Architektur

Die [Architekturbeschreibung nach arc42](docs/arc42.de.md) enthält Ziele, Bausteine, Abläufe, Entscheidungen und Risiken in einer Kurzfassung mit Diagrammen.

## Bauen

Voraussetzungen: macOS 15 oder neuer, Xcode mit Swift 6 und [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
xcodebuild -project Appmeister.xcodeproj -scheme Appmeister -configuration Release -derivedDataPath build build
```

Bauen, nach „Programme“ kopieren und starten:

```bash
tools/install.sh
```

Eine beglaubigte Version für die Weitergabe baut `tools/release.sh`. Dafür muss Xcode mit einem Entwicklerkonto angemeldet sein.

Die Erkennung liegt im Swift-Paket `Core` und läuft auch ohne Oberfläche:

```bash
cd Core
swift test
swift run appscan
```

## Vom selben Entwickler

- **Wortuhr**: die Uhrzeit in Worten, für Mac, iPhone und iPad
  ([App Store](https://apps.apple.com/de/app/id6826591590), [GitHub](https://github.com/Diavolezza/wortuhr))
- **CreepSmash**: Tower Defense für 1 bis 4 Spieler, für iPhone, iPad und Mac
  ([App Store](https://apps.apple.com/de/app/id6825708987), [GitHub](https://github.com/Diavolezza/CreepSmashIOS))
- **Puzzleknecht**: zeigt, wo ein Puzzleteil hingehört, für das iPhone
  ([App Store](https://apps.apple.com/de/app/id6840569304), [GitHub](https://github.com/Diavolezza/Puzzleknecht))

## Lizenz

[MIT](LICENSE). Enthalten ist [Sparkle](https://github.com/sparkle-project/Sparkle) mit [eigener Lizenz](App/Sparkle-LICENSE.txt).
