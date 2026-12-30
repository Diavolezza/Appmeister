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
            Image(nsImage: menuBarSymbol).accessibilityLabel("Appmeister")
            if model.updateCount > 0 { Text("\(model.updateCount)") }
        }

        Settings {
            SettingsView().environment(model)
        }
    }
}

/// Das App-Symbol einfarbig und ohne Hintergrund, gezeichnet auf einem Raster von 18 Punkten
@MainActor private let menuBarSymbol: NSImage = {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        func box(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, radius: CGFloat) {
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: size, height: size), xRadius: radius, yRadius: radius).fill()
        }
        NSColor.black.setFill()
        for (x, y) in [(0.5, 0.5), (6.75, 0.5), (13, 0.5), (0.5, 6.75), (0.5, 13)] { box(x, y, 4.5, radius: 1.2) }
        box(6.75, 6.75, 10.75, radius: 2.8)

        let arrow = NSBezierPath()
        arrow.lineWidth = 1.7
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        arrow.move(to: NSPoint(x: 12.125, y: 9.2))
        arrow.line(to: NSPoint(x: 12.125, y: 15))
        arrow.move(to: NSPoint(x: 9.425, y: 12.4))
        arrow.line(to: NSPoint(x: 12.125, y: 15.1))
        arrow.line(to: NSPoint(x: 14.825, y: 12.4))
        NSGraphicsContext.current?.compositingOperation = .destinationOut   // Der Pfeil ist ausgespart.
        arrow.stroke()
        return true
    }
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
