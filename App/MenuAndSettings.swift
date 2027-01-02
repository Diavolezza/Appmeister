import SwiftUI
import UpdateCore

struct MenuContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let updates = model.reports(.updates)
        let packages = model.brewItems.filter { !$0.pinned }
        if model.isScanning {
            Text(t("Scan läuft", "Scanning"))
        } else if model.updateCount == 0 {
            Text(model.result == nil ? t("Noch kein Scan", "No scan yet") : t("Keine Updates gefunden", "No updates found"))
        }
        if !updates.isEmpty {
            Section(t("Apps mit Update", "Apps with Updates")) {
                ForEach(updates.prefix(limit)) { report in
                    Button("\(report.app.name) \(report.decisive?.latest ?? "")") { if model.isSelf(report) { openMain() } else { model.open(report) } }
                }
                more(updates.count)
            }
        }
        if !packages.isEmpty {
            Section(t("Homebrew-Pakete mit Update", "Homebrew Packages with Updates")) {
                ForEach(packages.prefix(limit)) { item in
                    Button("\(item.name) \(item.latest)") { openMain() }
                }
                more(packages.count)
            }
        }
        Divider()
        Button(t("Fenster öffnen", "Open Window")) { openMain() }
        if let lastScan = model.lastScan { Text(lastScan) }
        Button(t("Jetzt scannen", "Scan Now")) { model.startScan() }.disabled(model.isScanning)
        SettingsLink { Text(t("Einstellungen", "Settings")) }
        HelpButton()
        Divider()
        Button(t("Beenden", "Quit")) { NSApp.terminate(nil) }
    }

    private let limit = 12

    @ViewBuilder private func more(_ count: Int) -> some View {
        if count > limit {
            Button(t("\(count - limit) weitere anzeigen", "Show \(count - limit) More")) { openMain() }
        }
    }

    private func openMain() {
        openWindow(id: "main")
        NSApp.activate()
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        @Bindable var localization = Localization.shared
        @Bindable var dock = DockIcon.shared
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
                Toggle(t("Symbol im Dock nur bei offenem Fenster", "Show Dock icon only while a window is open"), isOn: $dock.onlyWithWindow)
                if let error = model.loginItemError { Text(error).foregroundStyle(.red) }
                LabeledContent(t("Mitteilungen", "Notifications")) {
                    switch model.notificationStatus {
                    case nil: EmptyView()
                    case .notDetermined: Button(t("Erlauben", "Allow")) { Task { await model.requestNotifications() } }
                    case .denied:
                        Text(t("Nicht erlaubt", "Not allowed"))
                        Link(t("Systemeinstellungen", "System Settings"), destination: URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
                    default: Text(t("Erlaubt", "Allowed"))
                    }
                }
            }
            .task { await model.updateNotificationStatus() }
            // Nach einer Änderung in den Systemeinstellungen kommt man in die App zurück.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await model.updateNotificationStatus() }
            }
            OtherAppsSection()
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}
