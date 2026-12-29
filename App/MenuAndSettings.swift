import SwiftUI

struct MenuContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let updates = model.reports(.updates)
        if model.isScanning {
            Text("Scan läuft")
        } else if model.updateCount == 0 {
            Text(model.result == nil ? "Noch kein Scan" : "Keine Updates gefunden")
        }
        ForEach(updates.prefix(12)) { report in
            Button("\(report.app.name) \(report.decisive?.latest ?? "")") { model.open(report) }
        }
        if model.updateCount > min(updates.count, 12) {
            Text("Weitere im Fenster: \(model.updateCount - min(updates.count, 12))")
        }
        Divider()
        Button("Fenster öffnen") {
            openWindow(id: "main")
            NSApp.activate()
        }
        Button("Jetzt scannen") { model.startScan() }.disabled(model.isScanning)
        SettingsLink { Text("Einstellungen") }
        HelpButton()
        Divider()
        Button("Beenden") { NSApp.terminate(nil) }
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Toggle("Einmal am Tag scannen", isOn: $model.dailyScan)
                Picker("Ab", selection: $model.scanHour) {
                    ForEach(0..<24, id: \.self) { Text("\($0) Uhr").tag($0) }
                }
                .disabled(!model.dailyScan)
            } footer: {
                Text("Der Scan läuft nur, solange die App geöffnet ist. Das Fenster darf dabei geschlossen sein.")
            }
            Section {
                Toggle("Beim Anmelden starten", isOn: $model.startsAtLogin)
                if let error = model.loginItemError { Text(error).foregroundStyle(.red) }
                Button("Mitteilungen erlauben") { Task { await model.requestNotifications() } }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}
