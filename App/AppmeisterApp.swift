import SwiftUI

@main
struct AppmeisterApp: App {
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
            }
        }

        Window(t("Appmeister-Hilfe", "Appmeister Help"), id: "help") { HelpView() }
            .defaultSize(width: 580, height: 800)
            .commandsRemoved()
            .defaultLaunchBehavior(.suppressed)

        MenuBarExtra {
            MenuContent().environment(model)
        } label: {
            Image(nsImage: menuBarSymbol).accessibilityLabel("Appmeister")
            if model.updateCount > 0 { Text("\(model.updateCount)") }
        }

        Settings {
            SettingsView().environment(model)
        }
    }
}

/// In der Standardgröße wirkt das Symbol neben anderen in der Menüleiste zu klein.
@MainActor private let menuBarSymbol: NSImage = {
    let image = NSImage(systemSymbolName: "arrow.down.app", accessibilityDescription: "Appmeister")?
        .withSymbolConfiguration(.init(pointSize: 17, weight: .medium)) ?? NSImage()
    image.isTemplate = true   // passt sich hellen und dunklen Menüleisten an
    return image
}()

private let repository = URL(string: "https://github.com/Diavolezza/Appmeister")!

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
