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
                Button("Jetzt scannen") { model.startScan() }
                    .keyboardShortcut("r")
                    .disabled(model.isScanning)
            }
            CommandGroup(replacing: .help) {
                HelpButton().keyboardShortcut("?")
            }
        }

        Window("OSXAppUpdater-Hilfe", id: "help") { HelpView() }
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
