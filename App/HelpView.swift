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
        Topic(title: LocalText("Aktualisieren", "Updating"), symbol: "arrow.down.app", lines: [
            LocalText("**Aktualisieren** installiert das Update sofort, die App muss dafür beendet sein. **Öffnen** startet die App, das Update läuft dann dort.",
                      "**Update** installs the update right away, the app must not be running. **Open** launches the app, where you then run the update."),
            LocalText("Appmeister und Homebrew dürfen Apps nur austauschen, wenn Appmeister in den Systemeinstellungen unter „Datenschutz & Sicherheit“, „App-Verwaltung“ eingeschaltet ist.",
                      "Appmeister and Homebrew can only replace apps if Appmeister is enabled in System Settings under “Privacy & Security”, “App Management”."),
            LocalText("**An Homebrew übergeben:** Danach lässt sich die App hier per Knopf aktualisieren.",
                      "**Hand Over to Homebrew:** afterwards you can upgrade the app here with a button."),
        ]),
        Topic(title: LocalText("Scannen", "Scanning"), symbol: "arrow.clockwise", lines: [
            LocalText("Von Hand mit ⌘R, sonst einmal am Tag ab der Uhrzeit in den Einstellungen (⌘,). Dafür muss Appmeister laufen, das Fenster darf geschlossen sein.",
                      "Manually with ⌘R, otherwise once a day from the time set in Settings (⌘,). Appmeister must be running, the window may be closed."),
        ]),
        Topic(title: LocalText("Verlässlichkeit", "Reliability"), symbol: "checkmark.seal", lines: [
            LocalText("Neben der Version steht die Quelle. Ohne Zusatz ist die Angabe sicher, sonst steht „wahrscheinlich“ oder „unsicher“ dabei.",
                      "The source is shown next to the version. Without an addition the information is certain, otherwise it says “likely” or “uncertain”."),
            LocalText("**Möglicherweise neuer:** Nur der Homebrew-Katalog meldet eine neuere Version, oder es gibt eine Nachfolge-App. Bitte in der App selbst nachsehen.",
                      "**Possibly newer:** only the Homebrew catalog reports a newer version, or there is a successor app. Please check in the app itself."),
            LocalText("**Nicht prüfbar:** Für diese Apps ist keine Quelle bekannt, oder die Abfrage ist fehlgeschlagen. Mit „Melden“ kannst du sie vorschlagen.",
                      "**Can’t Check:** no source is known for these apps, or the check failed. Use “Report” to suggest them."),
        ]),
        Topic(title: LocalText("Ausnehmen", "Excluding"), symbol: "eye.slash", lines: [
            LocalText("Im Menü „…“ kannst du eine Version überspringen oder eine App von der Prüfung ausnehmen. Rückgängig machen lässt sich das in der Liste „Ausgenommen“.",
                      "The “…” menu lets you skip a version or exclude an app from checking. You can undo this in the “Excluded” list."),
        ]),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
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
                Link(t("Ausführliche Beschreibung auf GitHub", "Full description on GitHub"),
                     destination: repository.appending(path: t("blob/main/README.de.md", "blob/main/README.md")))
                    .padding(.leading, 42)
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    Text(t("Weitere Apps vom selben Entwickler", "More apps by the same developer")).font(.headline).accessibilityAddTraits(.isHeader)
                    HStack(spacing: 24) {
                        ForEach(OtherApp.all) { app in
                            Link(destination: app.url) {
                                HStack(spacing: 8) {
                                    Image(app.icon).resizable().frame(width: 28, height: 28)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)).accessibilityHidden(true)
                                    Text(verbatim: app.name)
                                }
                            }
                            .help(t(app.subtitle))
                        }
                    }
                }
                .padding(.leading, 42)
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.vertical, 18)
        }
        .frame(minWidth: 460, minHeight: 360)
    }
}
