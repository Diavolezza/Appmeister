import SwiftUI
import UpdateCore

struct HelpButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(t("Appmeister-Hilfe", "Appmeister Help")) {
            openWindow(id: "help")
            NSApp.activate()
        }
    }
}

struct HelpView: View {
    private struct Topic: Identifiable {
        let title: LocalText
        let symbol: String
        let lines: [LocalText]
        var id: LocalText { title }
    }

    private let topics = [
        Topic(title: LocalText("Überblick", "Overview"), symbol: "arrow.down.app", lines: [
            LocalText("Appmeister zeigt, für welche Apps im Programme-Ordner und für welche Homebrew-Pakete es Updates gibt.",
                      "Appmeister shows which apps in the Applications folder and which Homebrew packages have updates."),
            LocalText("„Öffnen“ startet die App, das Update läuft dann dort. Bei Apps aus dem App Store öffnet der Knopf die Seite im Store.",
                      "“Open” launches the app, where you then run the update. For App Store apps, the button opens the store page."),
            LocalText("**App-Store-Updates:** Der Knopf oben öffnet die Update-Seite im App Store. Dort lassen sich alle Store-Apps auf einmal aktualisieren.",
                      "**App Store Updates:** the button at the top opens the updates page in the App Store, where you can update all store apps at once."),
            LocalText("**Homebrew aktualisieren:** Der Knopf oben aktualisiert alle veralteten Homebrew-Pakete, „Aktualisieren“ in der Zeile nur das eine. Laufende Apps bitte vorher beenden. Damit Homebrew Apps austauschen kann, muss Appmeister in den Systemeinstellungen unter „Datenschutz & Sicherheit“, „App-Verwaltung“ eingeschaltet sein. Braucht ein Paket das Mac-Passwort, muss der Befehl im Terminal laufen.",
                      "**Upgrade Homebrew:** the button at the top upgrades all outdated Homebrew packages, “Upgrade” in a row only that one. Please quit running apps first. For Homebrew to replace apps, Appmeister must be enabled in System Settings under “Privacy & Security”, “App Management”. If a package needs your Mac password, run the command in Terminal."),
            LocalText("**An Homebrew übergeben:** In der Liste „Homebrew“ stehen Apps, die sich nicht selbst aktualisieren und die es in derselben Version bei Homebrew gibt. Apps, für die Homebrew weitere Pakete installieren würde, fehlen dort. Nach der Übergabe lassen sie sich hier per Knopf aktualisieren.",
                      "**Hand Over to Homebrew:** the “Homebrew” list shows apps that do not update themselves and that Homebrew offers in the same version. Apps for which Homebrew would install additional packages are not listed. After the handover, you can upgrade them here with a button."),
            LocalText("Aktualisierte Apps verschwinden kurz darauf von selbst aus der Liste. Ein neuer Scan ist dafür nicht nötig, auch wenn das Update im Terminal lief.",
                      "Updated apps disappear from the list shortly afterwards. No new scan is needed, even if the update ran in Terminal."),
        ]),
        Topic(title: LocalText("Scannen", "Scanning"), symbol: "arrow.clockwise", lines: [
            LocalText("**Von Hand:** Knopf rechts oben oder ⌘R.",
                      "**Manually:** button at the top right or ⌘R."),
            LocalText("**Automatisch:** einmal am Tag ab der Uhrzeit in den Einstellungen (⌘,). Dafür muss die App laufen, das Fenster darf geschlossen sein.",
                      "**Automatically:** once a day from the time set in Settings (⌘,). The app must be running, the window may be closed."),
            LocalText("In der Menüleiste steht die Zahl der Updates. Nach dem täglichen Scan kommt eine Mitteilung, wenn neue Updates dazugekommen sind. Ohne Internet wird der Scan später wiederholt.",
                      "The menu bar shows the number of updates. After the daily scan, a notification appears if there are new updates. Without internet, the scan is repeated later."),
            LocalText("**Symbol im Dock:** In den Einstellungen lässt es sich ausblenden, solange kein Fenster offen ist. Appmeister läuft dann in der Menüleiste weiter, „Fenster öffnen“ steht dort im Menü.",
                      "**Dock icon:** Settings let you hide it while no window is open. Appmeister then keeps running in the menu bar, where the menu contains “Open Window”."),
        ]),
        Topic(title: LocalText("Listen", "Lists"), symbol: "sidebar.left", lines: [
            LocalText("**Updates:** Apps und Homebrew-Pakete mit einer neueren Version.",
                      "**Updates:** apps and Homebrew packages with a newer version."),
            LocalText("**Möglicherweise neuer:** Abschnitt unter den Updates. Hier meldet nur der Homebrew-Katalog eine neuere Version, oder es gibt eine Nachfolge-App. Bitte in der App selbst nachsehen. Ist die App nach sieben Tagen noch nicht aktuell, zählt sie als Update.",
                      "**Possibly newer:** section below the updates. Here only the Homebrew catalog reports a newer version, or there is a successor app. Please check in the app itself. If the app is still not up to date after seven days, it counts as an update."),
            LocalText("**Homebrew:** alle installierten Casks und Formeln, die Zahl links zählt nur veraltete Pakete. Der kleine Knopf rechts kopiert den Befehl für das Terminal.",
                      "**Homebrew:** all installed casks and formulae. The number on the left counts outdated packages only. The small button on the right copies the Terminal command."),
            LocalText("**Orangener Punkt:** In dieser Liste gibt es etwas zu aktualisieren.",
                      "**Orange dot:** something in this list can be updated."),
            LocalText("**Statistik:** Anzahl der Aktualisierungen nach Woche, Monat, Jahr und insgesamt. Mitgezählt werden auch Updates, die im App Store oder in der App selbst gelaufen sind. Als Datum gilt der Scan, bei dem die neue Version aufgefallen ist.",
                      "**Statistics:** number of updates by week, month, year and in total. Updates run in the App Store or in the app itself are included. The date is that of the scan that detected the new version."),
            LocalText("**Nicht prüfbar:** Apps ohne bekannte Update-Quelle oder mit fehlgeschlagener Abfrage. Der Eintrag erscheint nur bei Bedarf.",
                      "**Can’t Check:** apps without a known update source or with a failed check. The entry appears only when needed."),
            LocalText("**Melden:** Der Knopf bei nicht prüfbaren Apps öffnet ein ausgefülltes Formular auf GitHub oder eine vorbereitete Mail. Enthalten sind Name, Kennung und Version der App sowie die Versionen von Appmeister und macOS. Übertragen wird erst etwas, wenn du es selbst abschickst.",
                      "**Report:** the button next to apps that can’t be checked opens a pre-filled form on GitHub or a prepared email. It contains the name, identifier and version of the app plus the versions of Appmeister and macOS. Nothing is sent until you submit it yourself."),
            LocalText("**Ausgenommen:** übersprungene Versionen und nicht geprüfte Apps.",
                      "**Excluded:** skipped versions and apps that are not checked."),
        ]),
        Topic(title: LocalText("Quelle und Verlässlichkeit", "Source and reliability"), symbol: "checkmark.seal", lines: [
            LocalText("Bei Updates steht neben der Version die Quelle, zum Beispiel App Store, Hersteller oder Homebrew-Katalog. Ohne Zusatz ist die Angabe sicher, sonst steht „wahrscheinlich“ oder „unsicher“ dabei.",
                      "For updates, the source is shown next to the version, for example App Store, Vendor or Homebrew catalog. Without an addition the information is certain, otherwise it says “likely” or “uncertain”."),
            LocalText("**Bitte gelegentlich in der App nachsehen:** Der Hinweis steht bei Apps, für die nur ein älterer oder unsicher zugeordneter Eintrag im Homebrew-Katalog vorliegt. Ein Update könnte dort unbemerkt bleiben.",
                      "**Please check in the app from time to time:** this hint appears for apps for which there is only an older or uncertainly matched entry in the Homebrew catalog. An update could go unnoticed there."),
            LocalText("Der Pfeil links in der Zeile zeigt die Angaben aller Quellen. Bei einem Update steht dort auch, was neu ist, sofern der Hersteller es angibt.",
                      "The arrow on the left of a row shows the information from all sources. For an update it also shows what’s new, if the vendor says so."),
        ]),
        Topic(title: LocalText("Fehler und Ideen melden", "Reporting bugs and ideas"), symbol: "ladybug", lines: [
            LocalText("Im Menü „Hilfe“ öffnet „Fehler melden“ ein Formular auf GitHub oder eine vorbereitete Mail. Die Versionen von Appmeister und macOS stehen schon darin. Übertragen wird erst etwas, wenn du es selbst abschickst.",
                      "In the “Help” menu, “Report a Bug” opens a form on GitHub or a prepared email. The versions of Appmeister and macOS are already filled in. Nothing is sent until you submit it yourself."),
        ]),
        Topic(title: LocalText("Versionen und Apps ausnehmen", "Excluding versions and apps"), symbol: "eye.slash", lines: [
            LocalText("**Version überspringen:** Die App verschwindet aus den Updates, bis eine andere Version gemeldet wird.",
                      "**Skip Version:** the app disappears from the updates until a different version is reported."),
            LocalText("**Nicht prüfen:** Die App wird nicht mehr abgefragt, solange die installierte Version gleich bleibt.",
                      "**Don’t Check:** the app is no longer checked as long as the installed version stays the same."),
            LocalText("Beides steht im Menü „…“ und lässt sich dort in der Liste „Ausgenommen“ rückgängig machen.",
                      "Both are in the “…” menu and can be undone there in the “Excluded” list."),
        ]),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(topics) { topic in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: topic.symbol).font(.title2).foregroundStyle(.tint).frame(width: 28)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(t(topic.title)).font(.headline).accessibilityAddTraits(.isHeader)
                            ForEach(topic.lines, id: \.self) { Text(LocalizedStringKey(t($0))).fixedSize(horizontal: false, vertical: true) }
                        }
                    }
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .frame(minWidth: 460, minHeight: 360)
    }
}
