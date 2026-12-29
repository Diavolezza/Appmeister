import SwiftUI

@main
struct OSXAppUpdaterApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("OSXAppUpdater", id: "main") {
            MainView()
                .environment(model)
                .frame(minWidth: 760, minHeight: 420)
        }
        .defaultSize(width: 980, height: 640)
        .commands {
            CommandGroup(after: .newItem) {
                Button(t("Jetzt scannen", "Scan Now")) { model.startScan() }
                    .keyboardShortcut("r")
                    .disabled(model.isScanning)
            }
            CommandGroup(replacing: .help) {
                HelpButton().keyboardShortcut("?")
            }
        }

        Window(t("OSXAppUpdater-Hilfe", "OSXAppUpdater Help"), id: "help") { HelpView() }
            .defaultSize(width: 580, height: 800)
            .commandsRemoved()
            .defaultLaunchBehavior(.suppressed)

        MenuBarExtra {
            MenuContent().environment(model)
        } label: {
            Image(systemName: "arrow.down.app")
            if model.updateCount > 0 { Text("\(model.updateCount)") }
        }

        Settings {
            SettingsView().environment(model)
        }
    }
}
