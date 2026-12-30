import AppKit
import CoreServices
import Observation

/// Zeigt das Symbol im Dock auf Wunsch nur, solange ein Fenster offen ist. Die Menüleiste bleibt davon unberührt.
@MainActor @Observable
final class DockIcon {
    static let shared = DockIcon()

    var onlyWithWindow: Bool {
        didSet { UserDefaults.standard.set(onlyWithWindow, forKey: "dockIconOnlyWithWindow"); update() }
    }

    private init() { onlyWithWindow = UserDefaults.standard.bool(forKey: "dockIconOnlyWithWindow") }

    fileprivate func start(atLogin: Bool) {
        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didChangeOcclusionStateNotification, NSWindow.willCloseNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                // Beim Schließen gilt das Fenster erst danach als unsichtbar.
                DispatchQueue.main.async { MainActor.assumeIsolated { DockIcon.shared.update() } }
            }
        }
        // Nach dem Anmelden soll kein Fenster aufgehen, wenn die App im Hintergrund bleiben soll.
        if atLogin, onlyWithWindow { DispatchQueue.main.async { MainActor.assumeIsolated { self.windows.forEach { $0.close() } } } }
        update()
    }

    /// Fenster mit Titelleiste, auch im Dock abgelegte. Das Menü in der Menüleiste gehört nicht dazu.
    private var windows: [NSWindow] {
        NSApp.windows.filter { $0.styleMask.contains(.titled) && ($0.isVisible || $0.isMiniaturized) }
    }

    private func update() {
        let policy: NSApplication.ActivationPolicy = onlyWithWindow && windows.isEmpty ? .accessory : .regular
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if policy == .regular { NSApp.activate() }   // Sonst fehlen die Menüs der App.
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let reason = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
        DockIcon.shared.start(atLogin: reason == keyAELaunchedAsLogInItem)
    }

    /// Ohne Fenster darf die App weiterlaufen, sie bleibt in der Menüleiste.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
