import SwiftUI
import UpdateCore

struct MenuContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let updates = model.reports(.updates)
        if model.isScanning {
            Text(t("Scan läuft", "Scanning"))
        } else if model.updateCount == 0 {
            Text(model.result == nil ? t("Noch kein Scan", "No scan yet") : t("Keine Updates gefunden", "No updates found"))
        }
        ForEach(updates.prefix(12)) { report in
            Button("\(report.app.name) \(report.decisive?.latest ?? "")") { model.open(report) }
        }
        if model.updateCount > min(updates.count, 12) {
            Text(t("Weitere im Fenster: \(model.updateCount - min(updates.count, 12))", "More in the window: \(model.updateCount - min(updates.count, 12))"))
        }
        Divider()
        Button(t("Fenster öffnen", "Open Window")) {
            openWindow(id: "main")
            NSApp.activate()
        }
        Button(t("Jetzt scannen", "Scan Now")) { model.startScan() }.disabled(model.isScanning)
        SettingsLink { Text(t("Einstellungen", "Settings")) }
        HelpButton()
        Divider()
        Button(t("Beenden", "Quit")) { NSApp.terminate(nil) }
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        @Bindable var localization = Localization.shared
        Form {
            Section {
                Picker(t("Sprache", "Language"), selection: $localization.choice) {
                    Text(t("Wie im System", "Same as system")).tag(Language?.none)
                    Text(verbatim: "Deutsch").tag(Language?.some(.de))
                    Text(verbatim: "English").tag(Language?.some(.en))
                }
            } footer: {
                Text(t("Die Standardmenüs von macOS wechseln erst nach einem Neustart der App.", "The standard macOS menus change after you restart the app."))
            }
            Section {
                Toggle(t("Einmal am Tag scannen", "Scan once a day"), isOn: $model.dailyScan)
                Picker(t("Ab", "From"), selection: $model.scanHour) {
                    ForEach(0..<24, id: \.self) { Text(t("\($0) Uhr", "\($0):00")).tag($0) }
                }
                .disabled(!model.dailyScan)
            } footer: {
                Text(t("Der Scan läuft nur, solange die App geöffnet ist. Das Fenster darf dabei geschlossen sein.", "Scans run only while the app is open. The window may be closed."))
            }
            Section {
                Toggle(t("Beim Anmelden starten", "Open at login"), isOn: $model.startsAtLogin)
                if let error = model.loginItemError { Text(error).foregroundStyle(.red) }
                Button(t("Mitteilungen erlauben", "Allow notifications")) { Task { await model.requestNotifications() } }
            }
            OtherAppsSection()
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}
