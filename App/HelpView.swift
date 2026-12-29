import SwiftUI

struct HelpButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("OSXAppUpdater-Hilfe") {
            openWindow(id: "help")
            NSApp.activate()
        }
    }
}

struct HelpView: View {
    private struct Topic: Identifiable {
        let title: String
        let symbol: String
        let lines: [String]
        var id: String { title }
    }

    private let topics = [
        Topic(title: "Überblick", symbol: "arrow.down.app", lines: [
            "OSXAppUpdater zeigt, für welche Apps im Programme-Ordner und für welche Homebrew-Pakete es Updates gibt. Installiert wird nichts.",
            "„Öffnen“ startet die App, das Update läuft dann dort. Bei Apps aus dem App Store öffnet der Knopf die Seite im Store.",
        ]),
        Topic(title: "Scannen", symbol: "arrow.clockwise", lines: [
            "**Von Hand:** Knopf rechts oben oder ⌘R.",
            "**Automatisch:** einmal am Tag ab der Uhrzeit in den Einstellungen (⌘,). Dafür muss die App laufen, das Fenster darf geschlossen sein.",
            "In der Menüleiste steht die Zahl der Updates. Nach dem täglichen Scan kommt eine Mitteilung, wenn neue Updates dazugekommen sind. Ohne Internet wird der Scan später wiederholt.",
        ]),
        Topic(title: "Listen", symbol: "sidebar.left", lines: [
            "**Updates:** Apps und Homebrew-Pakete mit einer neueren Version.",
            "**Möglicherweise neuer:** Abschnitt unter den Updates. Hier meldet nur der Homebrew-Katalog eine neuere Version, oder es gibt eine Nachfolge-App. Bitte in der App selbst nachsehen. Ist die App nach sieben Tagen noch nicht aktuell, zählt sie als Update.",
            "**Homebrew:** alle installierten Casks und Formeln, die Zahl links zählt nur veraltete Pakete. Bei diesen kopiert der Knopf rechts den Befehl für das Terminal.",
            "**Nicht prüfbar:** Apps ohne bekannte Update-Quelle oder mit fehlgeschlagener Abfrage. Der Eintrag erscheint nur bei Bedarf.",
            "**Ausgenommen:** übersprungene Versionen und nicht geprüfte Apps.",
        ]),
        Topic(title: "Quelle und Verlässlichkeit", symbol: "checkmark.seal", lines: [
            "Neben der Version steht die Quelle, zum Beispiel App Store, Hersteller oder Homebrew-Katalog. Ohne Zusatz ist die Angabe sicher, sonst steht „wahrscheinlich“ oder „unsicher“ dabei.",
            "Der Pfeil links in der Zeile zeigt die Angaben aller Quellen.",
        ]),
        Topic(title: "Versionen und Apps ausnehmen", symbol: "eye.slash", lines: [
            "**Version überspringen:** Die App verschwindet aus den Updates, bis eine andere Version gemeldet wird.",
            "**Nicht prüfen:** Die App wird nicht mehr abgefragt, solange die installierte Version gleich bleibt.",
            "Beides steht im Menü „…“ und lässt sich dort in der Liste „Ausgenommen“ rückgängig machen.",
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
                            Text(topic.title).font(.headline).accessibilityAddTraits(.isHeader)
                            ForEach(topic.lines, id: \.self) { Text(LocalizedStringKey($0)).fixedSize(horizontal: false, vertical: true) }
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
