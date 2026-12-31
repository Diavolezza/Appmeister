import SwiftUI

@main
struct AppmeisterApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Appmeister", id: "main") {
            MainView()
                .environment(model)
                .frame(minWidth: 760, minHeight: 420)
        }
        .defaultSize(width: 980, height: 640)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(t("Über Appmeister", "About Appmeister")) { showAbout() }
            }
            CommandGroup(after: .newItem) {
                Button(t("Jetzt scannen", "Scan Now")) { model.startScan() }
                    .keyboardShortcut("r")
                    .disabled(model.isScanning)
            }
            CommandGroup(replacing: .help) {
                HelpButton().keyboardShortcut("?")
                Link(t("Appmeister auf GitHub", "Appmeister on GitHub"), destination: repository)
                BugReportMenu()
            }
        }

        Window(t("Appmeister-Hilfe", "Appmeister Help"), id: "help") { HelpView() }
            .defaultSize(width: 580, height: 800)
            .commandsRemoved()
            .defaultLaunchBehavior(.suppressed)

        MenuBarExtra {
            MenuContent().environment(model)
        } label: {
            MenuBarLabel(count: model.updateCount).environment(model)
        }

        Settings {
            SettingsView().environment(model)
        }
    }
}

/// Eigene Ansicht, damit die Zahl nicht für jedes Bild der Animation neu ermittelt wird
private struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model
    let count: Int

    var body: some View {
        Image(nsImage: MenuBarSymbol.image(step: model.scanStep, besideNumber: count > 0)).accessibilityLabel("Appmeister")
        if count > 0 { Text("\(count)") }
    }
}

let repository = URL(string: "https://github.com/Diavolezza/Appmeister")!

/// Standardfenster von macOS, ergänzt um den Link zum Quelltext
@MainActor private func showAbout() {
    let centered = NSMutableParagraphStyle()
    centered.alignment = .center
    let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    let credits = NSMutableAttributedString(string: t("Quelltext und neue Versionen (MIT-Lizenz):", "Source code and new versions (MIT license):") + "\n",
                                            attributes: [.font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: centered])
    credits.append(NSAttributedString(string: "github.com/Diavolezza/Appmeister",
                                      attributes: [.font: font, .link: repository, .paragraphStyle: centered]))
    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    NSApp.activate()
}
