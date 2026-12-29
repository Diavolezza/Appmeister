import AppKit
import Observation
import ServiceManagement
import UpdateCore
import UserNotifications

enum Filter: String, CaseIterable, Identifiable {
    case updates, current, homebrew, uncheckable, ignored, all
    var id: Self { self }
    var title: String {
        switch self {
        case .updates: "Updates"
        case .current: "Aktuell"
        case .homebrew: "Homebrew"
        case .uncheckable: "Nicht prüfbar"
        case .ignored: "Ausgenommen"
        case .all: "Alle Apps"
        }
    }
    var symbol: String {
        switch self {
        case .updates: "arrow.down.circle"
        case .current: "checkmark.circle"
        case .homebrew: "mug"
        case .uncheckable: "questionmark.circle"
        case .ignored: "eye.slash"
        case .all: "square.grid.2x2"
        }
    }
}

@MainActor @Observable
final class AppModel {
    private(set) var result: ScanResult?
    private(set) var isScanning = false
    private(set) var progress = 0.0

    var dailyScan: Bool { didSet { defaults.set(dailyScan, forKey: "dailyScan"); scheduleCheck() } }
    var scanHour: Int { didSet { defaults.set(scanHour, forKey: "scanHour"); scheduleCheck() } }
    /// Pfad der App -> ignorierte Version. Mit der nächsten Version erscheint die App wieder.
    private(set) var ignored: [String: String] { didSet { defaults.set(ignored, forKey: "ignored") } }
    /// Pfad der App -> installierte Version, für die nicht geprüft wird
    private(set) var excluded: [String: String] { didSet { defaults.set(excluded, forKey: "excluded") } }
    private(set) var loginItemError: String?

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var timer: Timer?

    init() {
        defaults.register(defaults: ["dailyScan": true, "scanHour": 9])
        dailyScan = defaults.bool(forKey: "dailyScan")
        scanHour = defaults.integer(forKey: "scanHour")
        ignored = defaults.dictionary(forKey: "ignored") as? [String: String] ?? [:]
        excluded = defaults.dictionary(forKey: "excluded") as? [String: String] ?? [:]
        if let data = try? Data(contentsOf: Self.storage) { result = try? JSONDecoder().decode(ScanResult.self, from: data) }

        // Ein Timer auf die volle Uhrzeit liefe im Ruhezustand nicht. Deshalb wird regelmäßig und nach dem Aufwachen geprüft.
        timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.scheduleCheck() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(30))   // Das WLAN braucht nach dem Aufwachen einen Moment.
                self?.scheduleCheck()
            }
        }
        // Ergebnisse älterer Programmversionen enthalten die Homebrew-Pakete noch nicht.
        if result?.brewInstalled == nil { startScan() } else { scheduleCheck() }
    }

    // MARK: Scan

    func startScan() { run(daily: false) }

    private func scheduleCheck() {
        guard dailyScan, !isScanning else { return }
        let calendar = Calendar.current
        guard let due = calendar.date(bySettingHour: scanHour, minute: 0, second: 0, of: .now), due <= .now else { return }
        // Auch ein Scan von Hand nach der eingestellten Uhrzeit zählt für heute.
        if let last = result?.date, last >= due { return }
        run(daily: true)
    }

    private func run(daily: Bool) {
        guard !isScanning else { return }
        isScanning = true
        progress = 0
        Task {
            let new = await Scanner(excluded: excluded).scan { value in await MainActor.run { self.progress = value } }
            result = new
            isScanning = false
            save(new)
            if daily { await notify() }
        }
    }

    private static var storage: URL {
        URL.applicationSupportDirectory.appending(path: "OSXAppUpdater/letzter-scan.json")
    }

    private func save(_ result: ScanResult) {
        try? FileManager.default.createDirectory(at: Self.storage.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(result).write(to: Self.storage, options: .atomic)
    }

    // MARK: Auswertung

    func isIgnored(_ report: AppReport) -> Bool {
        [.update, .possible].contains(report.status) && ignored[report.id] == report.headline?.latest
    }

    func reports(_ filter: Filter) -> [AppReport] {
        (result?.apps ?? []).filter { report in
            if isExcluded(report) { return filter == .ignored || filter == .all }
            return switch filter {
            case .updates: report.status == .update && !isIgnored(report)
            case .current: report.status == .current || report.status == .system
            case .homebrew: false
            case .uncheckable: report.status == .uncheckable || report.status == .failed
            case .ignored: isIgnored(report)
            case .all: true
            }
        }
    }

    /// Nur der Homebrew-Katalog meldet eine neuere Version, oder es gibt eine Nachfolge-App. Zählt nicht als Update.
    var possible: [AppReport] {
        (result?.apps ?? []).filter { $0.status == .possible && !isIgnored($0) && !isExcluded($0) }
    }

    /// „Nicht prüfbar“ und „Homebrew“ erscheinen nur, wenn es dort Einträge gibt.
    var visibleFilters: [Filter] {
        Filter.allCases.filter { filter in
            switch filter {
            case .uncheckable: !reports(filter).isEmpty
            case .homebrew: !brewInstalled.isEmpty
            default: true
            }
        }
    }

    var brewInstalled: [BrewItem] { result?.brewInstalled ?? [] }

    var brewItems: [BrewItem] { result?.brew ?? [] }
    var updateCount: Int { reports(.updates).count + brewItems.filter { !$0.pinned }.count }

    func count(_ filter: Filter) -> Int {
        switch filter {
        case .updates: updateCount
        case .homebrew: brewInstalled.count
        default: reports(filter).count
        }
    }

    func isExcluded(_ report: AppReport) -> Bool { excluded[report.id] == report.app.versionKey }

    func toggleExclude(_ report: AppReport) {
        if isExcluded(report) {
            excluded[report.id] = nil
            if report.findings.isEmpty { startScan() }   // Für ausgenommene Apps liegt kein Ergebnis vor.
        } else {
            excluded[report.id] = report.app.versionKey
        }
    }

    func toggleIgnore(_ report: AppReport) {
        ignored[report.id] = isIgnored(report) ? nil : report.headline?.latest
    }

    // MARK: Aktionen

    func open(_ report: AppReport) {
        if report.decisive?.source == .appStore, let link = report.decisive?.link, let url = URL(string: link) {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.openApplication(at: URL(filePath: report.app.path), configuration: .init())
        }
    }

    func openWebsite(_ report: AppReport) {
        guard let url = website(report) else { return }
        NSWorkspace.shared.open(url)
    }

    func website(_ report: AppReport) -> URL? {
        report.findings.compactMap(\.link).filter { $0.hasPrefix("https://") }.compactMap(URL.init(string:)).first
    }

    // MARK: Mitteilung

    func requestNotifications() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    private func notify() async {
        guard updateCount > 0 else { return }
        await requestNotifications()
        let content = UNMutableNotificationContent()
        content.title = updateCount == 1 ? "1 Update gefunden" : "\(updateCount) Updates gefunden"
        let names = reports(.updates).map(\.app.name) + brewItems.filter { !$0.pinned }.map(\.name)
        content.body = names.prefix(5).joined(separator: ", ") + (names.count > 5 ? " und \(names.count - 5) weitere" : "")
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "daily", content: content, trigger: nil))
    }

    // MARK: Anmeldeobjekt

    var startsAtLogin: Bool {
        get { access(keyPath: \.startsAtLogin); return SMAppService.mainApp.status == .enabled }
        set {
            withMutation(keyPath: \.startsAtLogin) {
                do {
                    if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    loginItemError = nil
                } catch { loginItemError = error.localizedDescription }
            }
        }
    }
}
