# Architektur von Appmeister

[English](arc42.md)

Kurzfassung nach der [arc42-Vorlage](https://docs.arc42.org/home/). Die Nummern entsprechen den Abschnitten der Vorlage. Abschnitte ohne eigenen Inhalt fehlen. Funktionen, Quellen und bekannte Grenzen beschreibt die [README](../README.de.md).

## 1 Ziele

Appmeister zeigt in einer Liste, für welche Apps auf dem Mac es Updates gibt, unabhängig davon, woher die App stammt.

| Rang | Qualitätsziel | Bedeutung |
|---|---|---|
| 1 | Verlässlichkeit | Zu jedem gemeldeten Update gibt es die neue Version. Unsichere Angaben sind als solche erkennbar. |
| 2 | Datensparsamkeit | Kein eigener Server, keine Übertragung der App-Liste, so wenige Anfragen wie möglich. |
| 3 | Energieeffizienz | Zwischen den Scans arbeitet die App nur, wenn sich etwas geändert hat. |
| 4 | Schutz vor ungewollten Änderungen | Ohne Klick wird keine App und kein Paket verändert. |

## 2 Randbedingungen

- macOS 15 oder neuer, Swift 6, SwiftUI, Sparkle als einzige fremde Bibliothek
- Verteilung über GitHub und Homebrew mit Developer ID und Beglaubigung durch Apple. Im App Store ist die App nicht möglich, weil sie ohne Sandbox läuft: Sie liest fremde Apps und startet `brew`.
- Apple bietet keine Schnittstelle, um Updates aus dem App Store zu starten.
- Appmeister und Homebrew dürfen Apps nur austauschen, wenn Appmeister in den Systemeinstellungen unter „App-Verwaltung“ eingeschaltet ist.

## 3 Kontext

```mermaid
flowchart LR
    user([Benutzer])
    am[["Appmeister"]]
    apps[Programme-Ordner]
    brew[Homebrew auf dem Mac]
    store[App Store]
    vendors[Update-Adressen und Webseiten<br/>der Hersteller]
    github[GitHub]
    catalog[Homebrew-Katalog<br/>formulae.brew.sh]

    user -- "scannt, aktualisiert" --> am
    apps -- "Name, Kennung, Version" --> am
    am <-- "Pakete abfragen, aktualisieren, übernehmen" --> brew
    store -- "Version, Neuerungen" --> am
    vendors -- "Version, Neuerungen" --> am
    github -- "Versionen, Quellenliste" --> am
    catalog -- "alle Casks" --> am
```

Alle Abfragen im Internet laufen über `https`. Der App Store erfährt die Kennung der abgefragten App, ein Hersteller den Aufruf seiner Adresse.

## 4 Lösungsstrategie

- **Mehrere Quellen je App, eine feste Rangfolge.** Jede Quelle liefert eine Angabe mit Verlässlichkeit. Es gilt die ranghöchste, die geantwortet hat.
- **Erkennung getrennt von der Oberfläche.** Das Paket `UpdateCore` kennt kein SwiftUI. Es läuft in den Tests und im Kommandozeilenprogramm `appscan`.
- **Ereignisse statt Abfragen in kurzen Abständen.** macOS meldet Änderungen im Programme-Ordner und bei Homebrew.
- **Quellen als Daten.** Neue Einträge in `sources.json` gelten ohne neue Programmversion.

## 5 Bausteine

```mermaid
flowchart TB
    subgraph app["Appmeister (App/)"]
        views["Ansichten<br/>MainView, MenuAndSettings,<br/>StatisticsView, HelpView"]
        model["AppModel<br/>Zustand, Zeitplan, Aktionen"]
    end
    subgraph core["UpdateCore (Core/)"]
        scanner["Scanner"]
        inventory["AppInventory"]
        sources["Quellen<br/>AppStore, Sparkle, Electron, GitHub,<br/>Vendor, CaskCatalog"]
        homebrew["Homebrew"]
        web["Web<br/>Abruf und Zwischenspeicher"]
        notes["ReleaseNotes"]
    end
    cli["appscan"]

    views --> model
    model --> scanner
    model --> notes
    cli --> scanner
    scanner --> inventory
    scanner --> sources
    scanner --> homebrew
    sources --> web
    notes --> web
```

| Baustein | Aufgabe |
|---|---|
| `AppModel` | Hält das Ergebnis und die Einstellungen, startet Scans und Aktualisierungen, verschickt Mitteilungen |
| `Scanner` | Bildet je App einen `AppReport` aus den Angaben der Quellen, höchstens acht Apps gleichzeitig |
| `AppInventory` | Liest Name, Kennung, Version und Herkunft der installierten Apps |
| `CaskCatalog` | Ordnet Apps den Einträgen im Homebrew-Katalog zu und ermittelt, welche sich übergeben lassen |
| `SourceList` | Lädt `sources.json` mit den Quellen für Apps ohne eigene Update-Adresse |
| `Homebrew` | Ruft `brew` auf und wertet die Ausgabe aus |
| `SelfUpdate` | Lädt eine neue Version von Appmeister, prüft sie und tauscht die App aus |
| `SparkleUpdate` | Aktualisiert Apps, die Sparkle nutzen |
| `InstallRun` | Legt die Reihenfolge fest, wenn alle Updates installiert werden |
| `FolderWatcher` | Meldet Änderungen in Ordnern (FSEvents) |
| `ReleaseNotes` | Lädt die Angaben unter „Was ist neu?“ |
| `UpdateHistory` | Vergleicht zwei Ergebnisse und zählt die Aktualisierungen für die Statistik |

## 6 Abläufe

### Scan

```mermaid
sequenceDiagram
    participant M as AppModel
    participant S as Scanner
    participant I as AppInventory
    participant Q as Quellen
    participant B as brew

    M->>S: scan()
    S->>I: installierte Apps lesen
    par
        S->>Q: Katalog und Quellenliste laden
    and
        S->>B: outdated, list
    end
    loop je App, acht gleichzeitig
        S->>Q: passende Quellen abfragen
        Q-->>S: Angabe mit Verlässlichkeit
    end
    S-->>M: ScanResult
    M->>M: speichern, Statistik, Mitteilung
```

Ist der Katalog oder die Mehrheit der Quellen nicht erreichbar, gilt der Scan als fehlgeschlagen und das vorige Ergebnis bleibt stehen.

### Nach einem Update

1. macOS meldet eine Änderung im Programme-Ordner. Die Meldungen werden 15 Sekunden gesammelt.
2. Appmeister liest die Versionen der Apps mit offenem Update von der Festplatte.
3. Nur für Apps mit geänderter Version werden die Quellen neu abgefragt.

Einige Apps legen Updates in anderen Ordnern ab. Deshalb wird derselbe Vergleich auch beim Wechsel zu Appmeister und etwa alle zehn Minuten ausgeführt.

### Alle Updates installieren

1. Zuerst aktualisiert `brew` die veralteten Pakete.
2. Danach folgen die Apps mit Sparkle, eine nach der anderen. Laufende Apps werden übersprungen.
3. Zuletzt kommt Appmeister selbst, weil es danach neu startet. Ist vorher etwas fehlgeschlagen, bleibt dieser Schritt aus, damit die Meldungen sichtbar bleiben.

### Übergabe an Homebrew

Angeboten werden Apps, die sich nicht selbst aktualisieren und zu denen genau ein Cask mit derselben Version und ohne weitere Abhängigkeiten passt. `brew install --cask --adopt` lädt den Cask, vergleicht die Versionen und behält die vorhandene App.

## 7 Verteilung

Die App liegt unter `/Applications`, dazu kommen drei Ablagen im Benutzerordner:

| Ort | Inhalt |
|---|---|
| `~/Library/Application Support/Appmeister` | Letztes Ergebnis und Statistik |
| `~/Library/Caches/Appmeister` | Homebrew-Katalog und Quellenliste |
| Einstellungen von `de.wanner-it.osxappupdater` | Uhrzeit, übersprungene Versionen, ausgenommene Apps |

`tools/release.sh` baut, signiert und beglaubigt eine Version. Veröffentlicht wird sie als ZIP-Datei auf GitHub und als Cask im Repository [homebrew-tap](https://github.com/Diavolezza/homebrew-tap).

## 8 Übergreifende Konzepte

- **Zweisprachigkeit:** Texte stehen als Paar aus Deutsch und Englisch direkt im Code (`t("…", "…")` in der App, `LocalText` im Kern). Die Sprache lässt sich ohne Neustart umschalten.
- **Zwischenspeicher:** `Web.cached` verwendet eine Kopie bis zu einem Höchstalter. Danach wird per ETag geprüft, ob sich etwas geändert hat.
- **Fehler:** Eine Quelle bricht den Scan nicht ab. Ihr Fehler steht in den Einzelheiten der App.
- **Fremde Daten:** Einträge der Quellenliste sind nur Adressen und Suchmuster. Appmeister führt daraus keinen Code aus und akzeptiert dort nur `https`. Eine neue Version von Appmeister wird nur mit passender Signatur und Beglaubigung installiert.

## 9 Entscheidungen

| Entscheidung | Grund | Folge |
|---|---|---|
| Fremde Apps nur über Homebrew oder Sparkle austauschen | Beide prüfen die geladene Datei. Bei anderen Verfahren kennt nur die App selbst Lizenz, Staffelung und Signatur. | Übrige Apps werden geöffnet und dort aktualisiert. |
| Sparkle einbinden, statt die Dateien selbst zu laden | Prüfung der Signatur und Austausch sind erprobt und verhalten sich wie in der App selbst. | Eine fremde Bibliothek, die App wird etwa 3 MB größer. |
| Meldet nur der Katalog eine neue Version, zählt sie erst nach sieben Tagen als Update. | Hersteller verteilen Updates in Etappen, die App bietet es dann noch nicht an. | Eigener Abschnitt „Möglicherweise neuer“ |
| Eigene Aktualisierung ohne Sparkle | Laden, Prüfen und Austauschen brauchen nur Bordmittel von macOS. Installiert wird nur eine neuere, vom selben Entwickler signierte und von Apple beglaubigte Version. | Kein eigener Feed, dafür eigener Code für einen kritischen Schritt |
| Quellenliste im Repository | Neue Apps lassen sich ergänzen, ohne eine Version zu veröffentlichen. | Eine Anfrage am Tag und je Scan von Hand an GitHub |
| `brew` als Programm aufrufen | Homebrew hat keine stabile Programmierschnittstelle, die JSON-Ausgabe ist dokumentiert. | Passwortabfragen sind nicht möglich, solche Pakete brauchen das Terminal. |
| Vorabversionen nur anzeigen, wenn selbst eine installiert ist | Wer die stabile Version nutzt, will keine Beta. | Der Kanal wird aus der installierten Version abgeleitet. |
| Meldungen über GitHub oder Mail statt automatisch | Datensparsamkeit | Der Benutzer sieht und verschickt den Entwurf selbst. |
| Alte Kennung `osxappupdater` behalten | Einstellungen und Erlaubnisse bleiben nach der Umbenennung gültig. | Name und Kennung weichen voneinander ab. |

## 11 Risiken und technische Schulden

| Risiko oder Schuld | Umgang damit |
|---|---|
| Ein Hersteller baut seine Webseite um, das Suchmuster passt nicht mehr. | Die App erscheint unter „Nicht prüfbar“ und lässt sich melden. Die Korrektur in `sources.json` gilt spätestens am nächsten Tag. |
| Apple ändert die Store-Seite, die zusätzlich zur Abfrage gelesen wird. | Die offizielle Abfrage bleibt als Grundlage. |
| Die Zuordnung zum Katalog kann falsch sein, wenn nur der Name passt. | Die Angabe gilt als unsicher und wird gekennzeichnet. |
| Die Ausgabe von `brew` ändert sich, vor allem die Fehlermeldungen. | JSON wird bevorzugt, unbekannte Fehler werden im Wortlaut angezeigt. |
| Die Oberfläche hat keine automatischen Tests. | Tests gibt es für den Kern, die Oberfläche wird von Hand geprüft. |
| Eine Person betreut die App. | Diese Beschreibung und offener Quelltext |

## 12 Glossar

| Begriff | Bedeutung |
|---|---|
| Cask | Homebrew-Paket für eine App mit Oberfläche |
| Formel | Homebrew-Paket für ein Kommandozeilenprogramm oder eine Bibliothek |
| Tap | Zusätzliche Paketquelle für Homebrew |
| Sparkle | Verbreitete Bibliothek, mit der Mac-Apps sich selbst aktualisieren |
| Übergabe | Homebrew übernimmt eine schon installierte App in seine Verwaltung |
