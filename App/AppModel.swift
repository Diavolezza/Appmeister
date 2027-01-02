import AppKit
import Observation
import ServiceManagement
import UpdateCore
import UserNotifications

enum Filter: String, CaseIterable, Identifiable {
    case updates, current, homebrew, uncheckable, ignored, all, statistics
    var id: Self { self }
    @MainActor var title: String {
        switch self {
        case .updates: "Updates"
        case .current: t("Aktuell", "Up to Date")
        case .homebrew: "Homebrew"
        case .uncheckable: t("Nicht prüfbar", "Can't Check")
        case .ignored: t("Ausgenommen", "Excluded")
        case .all: t("Alle Apps", "All Apps")
        case .statistics: t("Statistik", "Statistics")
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
        case .statistics: "chart.bar"
        }
    }
}

@MainActor @Observable
final class AppModel {
    private(set) var result: ScanResult?
    private(set) var history: UpdateHistory
    private(set) var isScanning = false
    private(set) var progress = 0.0
    /// Bild des Symbols in der Menüleiste, außerhalb eines Scans immer 0
    private(set) var scanStep = 0

    var dailyScan: Bool { didSet { defaults.set(dailyScan, forKey: "dailyScan"); scheduleCheck() } }
    var scanHour: Int { didSet { defaults.set(scanHour, forKey: "scanHour"); scheduleCheck() } }
    /// Pfad der App -> ignorierte Version. Mit der nächsten Version erscheint die App wieder.
    private(set) var ignored: [String: String] { didSet { defaults.set(ignored, forKey: "ignored") } }
    /// Pfad der App -> installierte Version, für die nicht geprüft wird
    private(set) var excluded: [String: String] { didSet { defaults.set(excluded, forKey: "excluded") } }
    private(set) var pending: [String: Pending] { didSet { defaults.set(try? JSONEncoder().encode(pending), forKey: "pending") } }
    /// Der letzte Scan ist gescheitert. Angezeigt wird weiterhin das vorige Ergebnis.
    private(set) var lastFailure: Date?
    private(set) var loginItemError: String?
    /// Laufende und gescheiterte Aktualisierungen, Schlüssel ist `BrewItem.id`
    private(set) var upgrades: [String: Upgrade] = [:]
    /// `done` gilt, bis die Liste neu eingelesen ist. Ohne diesen Stand stünde dort kurz wieder „Aktualisieren“.
    enum Upgrade: Equatable { case waiting, running, done, failed(LocalText) }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var brewWatcher: FolderWatcher?
    @ObservationIgnored private var upgradeQueue: [BrewItem] = []
    @ObservationIgnored private var isAnimating = false
    @ObservationIgnored private var isRechecking = false
    @ObservationIgnored private var recheckPause = Date.distantPast

    init() {
        defaults.register(defaults: ["dailyScan": true, "scanHour": 9])
        dailyScan = defaults.bool(forKey: "dailyScan")
        scanHour = defaults.integer(forKey: "scanHour")
        ignored = defaults.dictionary(forKey: "ignored") as? [String: String] ?? [:]
        excluded = defaults.dictionary(forKey: "excluded") as? [String: String] ?? [:]
        pending = defaults.data(forKey: "pending").flatMap { try? JSONDecoder().decode([String: Pending].self, from: $0) } ?? [:]
        history = Self.loadHistory()
        if let data = try? Data(contentsOf: Self.storage) { result = try? JSONDecoder().decode(ScanResult.self, from: data) }

        // Ein Timer auf die volle Uhrzeit liefe im Ruhezustand nicht. Deshalb wird regelmäßig und nach dem Aufwachen geprüft.
        timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.scheduleCheck()
                await self?.recheckChanged()
            }
        }
        timer?.tolerance = 120
        // Einige Apps legen Updates in anderen Ordnern ab. Dafür wird auch beim Wechsel in diese App nachgesehen.
        watcher = FolderWatcher(["/Applications", NSHomeDirectory() + "/Applications"], latency: 15) { [weak self] in
            Task { @MainActor in await self?.recheckChanged() }
        }
        // Pakete können auch im Terminal aktualisiert werden.
        let brewFolders = Homebrew.folders.filter { FileManager.default.fileExists(atPath: $0) }
        if !brewFolders.isEmpty {
            brewWatcher = FolderWatcher(brewFolders, latency: 15) { [weak self] in
                Task { @MainActor in await self?.recheckPackages() }
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.recheckChanged() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(30))   // Das WLAN braucht nach dem Aufwachen einen Moment.
                self?.scheduleCheck()
            }
        }
        // Ergebnisse älterer Programmversionen enthalten die Homebrew-Pakete noch nicht.
        if result?.brewInstalled == nil { startScan() } else { scheduleCheck() }
        Task { await recheckPackages() }
    }

    // MARK: Scan

    func startScan() { run(daily: false) }

    private func scheduleCheck() {
        guard dailyScan, !isScanning else { return }
        let calendar = Calendar.current
        guard let due = calendar.date(bySettingHour: scanHour, minute: 0, second: 0, of: .now), due <= .now else { return }
        if let lastFailure {
            guard Date.now.timeIntervalSince(lastFailure) >= 1800 else { return }
        } else if let last = result?.date, last >= due {
            return   // Auch ein Scan von Hand nach der eingestellten Uhrzeit zählt für heute.
        }
        run(daily: true)
    }

    /// Acht Bilder je Sekunde genügen und kosten kaum Energie. Ohne Scan läuft hier nichts.
    private func animateSymbol() async {
        guard !isAnimating, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        isAnimating = true
        defer { isAnimating = false }
        while isScanning || scanStep != 0 {   // Der letzte Durchgang läuft zu Ende, sonst springt der Pfeil.
            scanStep = (scanStep + 1) % MenuBarSymbol.steps
            try? await Task.sleep(for: .milliseconds(125), tolerance: .milliseconds(30))
        }
    }

    private func run(daily: Bool) {
        guard !isScanning else { return }
        isScanning = true
        progress = 0
        Task { await animateSymbol() }
        Task {
            var new = await Scanner(excluded: excluded).scan(refreshSources: !daily) { value in await MainActor.run { self.progress = value } }
            isScanning = false
            if new.isIncomplete == true {
                lastFailure = .now
                if result == nil { result = new }
                return
            }
            lastFailure = nil
            pending = Pending.update(pending, apps: new.apps, date: new.date)
            if new.brewInstalled == nil, let result {   // Homebrew war nicht abfragbar, der vorige Stand gilt weiter.
                new.brew = result.brew
                new.brewInstalled = result.brewInstalled
            }
            apply(new)
            upgrades = upgrades.filter { $0.value == .running || $0.value == .waiting }
            appUpdates = appUpdates.filter { [.running, .waiting, .done].contains($0.value) }
            await notify(show: daily)
            // Der Scan kann eine App gelesen haben, bevor ihr Update fertig war. Bis zur neuen Abfrage bleibt es bei „Aktualisiert“.
            await recheckChanged(now: true)
            let stale = Set(Scanner.changed((result?.apps ?? []).filter { appUpdates[$0.id] == .done }).map(\.id))
            appUpdates = appUpdates.filter { $0.value != .done || stale.contains($0.key) }
            await recheckPackages()
        }
    }

    private static var storage: URL {
        URL.applicationSupportDirectory.appending(path: "Appmeister/letzter-scan.json")
    }

    private static var historyStorage: URL {
        URL.applicationSupportDirectory.appending(path: "Appmeister/statistik.json")
    }

    private static func loadHistory() -> UpdateHistory {
        guard let data = try? Data(contentsOf: historyStorage) else { return UpdateHistory(since: .now) }
        if let history = try? JSONDecoder().decode(UpdateHistory.self, from: data) { return history }
        // Eine unlesbare Datei bleibt erhalten, damit die Zahlen nicht verloren gehen.
        try? FileManager.default.moveItem(at: historyStorage, to: historyStorage.appendingPathExtension("defekt"))
        return UpdateHistory(since: .now)
    }

    /// Übernimmt ein neues Ergebnis und zählt, was sich seit dem vorigen aktualisiert hat.
    private func apply(_ new: ScanResult) {
        if let result { history.record(from: result, to: new) }
        result = new
        save(history, to: Self.historyStorage)
        save(new, to: Self.storage)
    }

    private func save(_ value: some Encodable, to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(value).write(to: url, options: .atomic)
    }

    /// „Letzter Scan“ mit Datum und Uhrzeit, für Fenster und Menüleiste
    var lastScan: String? {
        (result?.date).map { t("Letzter Scan: ", "Last scan: ") + $0.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Localization.shared.locale)) }
    }

    // MARK: Nach einem Update

    /// Vergleicht die Apps mit offenen Updates mit dem Programme-Ordner und prüft geänderte sofort neu.
    /// Nach einem Ausfall einer Quelle ist zehn Minuten Pause, außer Appmeister hat die App gerade selbst aktualisiert (`now`).
    private func recheckChanged(now: Bool = false) async {
        if now { while isRechecking { try? await Task.sleep(for: .milliseconds(300)) } }
        guard !isScanning, !isRechecking, now || recheckPause < .now, let before = result else { return }
        let open = before.apps.filter { [.update, .possible].contains($0.status) }
        guard !open.isEmpty else { return }
        isRechecking = true
        defer { isRechecking = false }
        let changed = await Task.detached { Scanner.changed(open) }.value
        guard !changed.isEmpty else { return }
        let reports = await Scanner(excluded: excluded).recheck(changed, known: before.apps.map(\.app))
        // Ein Scan, der inzwischen gelaufen ist, hat die neueren Angaben.
        guard !isScanning, var new = result, new.date == before.date else { return }
        for report in reports {
            if report.status == .failed {
                recheckPause = .now.addingTimeInterval(600)
            } else if let index = new.apps.firstIndex(where: { $0.id == report.id }) {
                new.apps[index] = report
                // Ohne diese neuen Angaben bliebe es bis zum nächsten Scan bei „Aktualisiert“.
                if appUpdates[report.id] != .running { appUpdates[report.id] = nil }
            }
        }
        apply(new)
    }

    /// brew wird nur befragt, wenn eines der offenen Pakete inzwischen aktualisiert oder entfernt wurde.
    private func recheckPackages() async {
        guard !isScanning, !isUpgrading, let before = result else { return }
        let open = before.brew + (before.brewInstalled ?? []).filter(\.isOutdated)
        guard !open.isEmpty, await Task.detached(operation: { !Homebrew.changed(open).isEmpty }).value,
              let packages = await Scanner(excluded: excluded).packages(before.apps.map(\.app)),
              !isScanning, !isUpgrading, var new = result, new.date == before.date else { return }
        new.brew = packages.brew
        new.brewInstalled = packages.installed
        apply(new)
        await recheckChanged()
    }

    // MARK: Homebrew

    /// Der veraltete Cask zu einer App, für die Homebrew die maßgebliche Quelle ist
    func cask(for report: AppReport) -> BrewItem? {
        guard report.decisive?.source == .homebrew, report.decisive?.isNewer == true else { return nil }
        return brewInstalled.first { $0.isCask && $0.token == report.app.caskToken && $0.isOutdated }
    }

    /// Alles, was unter „Updates“ steht und sich mit Homebrew aktualisieren lässt
    var upgradable: [BrewItem] {
        (reports(.updates).compactMap(cask) + brewItems).filter { isOpen($0) && !$0.isSelf }
    }

    /// Gilt, bis alle Pakete fertig sind und die Liste neu eingelesen ist.
    private(set) var isUpgrading = false
    private var upgradeTask: Task<Void, Never>?

    /// Eben aktualisiert, die Quellen dieser App werden noch neu abgefragt.
    func isUpgraded(_ report: AppReport) -> Bool {
        if appUpdates[report.id] == .done { return true }
        guard let token = report.app.caskToken else { return false }
        return upgrades.contains { $0.value == .done && $0.key.hasPrefix("cask/") && $0.key.hasSuffix("/" + token) }   // Davor kann ein Tap stehen.
    }

    private func isOpen(_ item: BrewItem) -> Bool { item.isOutdated && !item.pinned && upgrades[item.id] != .done }

    func upgrade(_ items: [BrewItem]) {
        let new = items.filter { ![.waiting, .running, .done].contains(upgrades[$0.id]) }
        guard !new.isEmpty else { return }
        for item in new { upgrades[item.id] = .waiting }
        upgradeQueue += new
        guard !isUpgrading else { return }
        isUpgrading = true
        upgradeTask = Task { await runUpgrades() }
    }

    private func runUpgrades() async {
        defer { isUpgrading = false }
        // Während die Liste neu eingelesen wird, kann ein weiteres Paket dazukommen.
        while !upgradeQueue.isEmpty { await upgradeQueued() }
    }

    private func upgradeQueued() async {
        let scanner = Scanner(excluded: excluded)
        while !upgradeQueue.isEmpty {
            let item = upgradeQueue.removeFirst()
            // brew würde eine laufende App beenden, ungesicherte Arbeit wäre verloren.
            if let name = runningApp(of: item) {
                upgrades[item.id] = .failed(LocalText("\(name) läuft noch. Bitte erst beenden.", "\(name) is still running. Please quit it first."))
                continue
            }
            upgrades[item.id] = .running
            let failure = await scanner.upgrade(item)
            upgrades[item.id] = failure.map(Upgrade.failed) ?? .done
        }
        // Mit einem Paket aktualisiert brew oft auch andere. Deshalb zählt am Ende nur sein eigener Stand.
        if let apps = result?.apps.map(\.app), let packages = await scanner.packages(apps), var new = result {
            new.brew = packages.brew
            new.brewInstalled = packages.installed
            apply(new)
            let outdated = Set(packages.installed.filter(\.isOutdated).map(\.id))
            await recheckChanged(now: true)
            upgrades = upgrades.filter { key, state in
                state == .waiting || state == .running || (outdated.contains(key) && state != .done)
            }
        }
    }

    /// Stand der Übergaben an Homebrew, der Schlüssel ist die Kennung des Eintrags
    private(set) var adoptions: [String: Upgrade] = [:]

    func adopt(_ report: AppReport) async {
        guard let cask = report.adoptableCask, adoptions[report.id] != .running else { return }
        adoptions[report.id] = .running
        let scanner = Scanner(excluded: excluded)
        if let failure = await scanner.adopt(cask: cask) {
            adoptions[report.id] = .failed(failure)
            return
        }
        var app = report.app
        app.caskToken = cask
        let known = result?.apps.map(\.app) ?? []
        let checked = await scanner.recheck([app], known: known).first
        let packages = await scanner.packages(known.map { $0.id == app.id ? app : $0 })
        adoptions[report.id] = nil
        guard var new = result, let checked, let index = new.apps.firstIndex(where: { $0.id == checked.id }) else { return }
        new.apps[index] = checked
        if let packages {
            new.brew = packages.brew
            new.brewInstalled = packages.installed
        }
        apply(new)
    }

    private func runningApp(of item: BrewItem) -> String? {
        guard item.isCask else { return nil }
        if item.isSelf { return "Appmeister" }
        let paths = Set((result?.apps ?? []).filter { $0.app.caskToken == item.token }.map(\.app.path))
        return NSWorkspace.shared.runningApplications.first { paths.contains($0.bundleURL?.path ?? "") }?.localizedName
    }

    // MARK: Sparkle

    /// Aktualisierungen von Apps mit Sparkle, der Schlüssel ist die Kennung des Eintrags
    private(set) var appUpdates: [String: Upgrade] = [:]

    func canUpdate(_ report: AppReport) -> Bool { !isSelf(report) && SparkleUpdate.isPossible(for: report) }

    func update(_ report: AppReport) async {
        guard ![.running, .done].contains(appUpdates[report.id]) else { return }
        if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleURL?.path == report.app.path }) {
            let name = report.app.name
            appUpdates[report.id] = .failed(LocalText("\(name) läuft noch. Bitte erst beenden.", "\(name) is still running. Please quit it first."))
            return
        }
        appUpdates[report.id] = .running
        switch await SparkleUpdate.run(report) {
        case .installed:
            appUpdates[report.id] = .done
            await recheckChanged(now: true)
        case .afterQuit:
            appUpdates[report.id] = .failed(LocalText("\(report.app.name) wurde inzwischen geöffnet. Das Update wird nach dem Beenden installiert.",
                                                      "\(report.app.name) has been opened in the meantime. The update will be installed after you quit it."))
        case .failed(let text):
            appUpdates[report.id] = .failed(text)
        }
    }

    // MARK: Alle Updates installieren

    private(set) var isInstallingAll = false

    /// Apps mit offenem Update, die Sparkle austauschen kann
    private var updatableApps: [AppReport] {
        reports(.updates).filter { cask(for: $0) == nil && canUpdate($0) && !isUpgraded($0) }
    }

    /// Appmeister selbst, sofern die laufende App ein Update hat und nicht über Homebrew installiert ist
    private var ownUpdate: AppReport? {
        reports(.updates).first { isSelf($0) && $0.app.path == Bundle.main.bundlePath && $0.decisive?.isNewer == true && cask(for: $0) == nil }
    }

    /// So viele der offenen Updates kann Appmeister selbst installieren.
    var installableCount: Int { upgradable.count + updatableApps.count + (ownUpdate == nil ? 0 : 1) }

    /// Erst Homebrew, dann Apps mit Sparkle, zuletzt Appmeister, weil es danach neu startet
    func installAll() async {
        guard !isInstallingAll else { return }
        isInstallingAll = true
        defer { isInstallingAll = false }
        let packages = upgradable
        let apps = updatableApps.map(\.id)
        for id in apps where appUpdates[id] != .running { appUpdates[id] = .waiting }
        await InstallRun.run(packages: {
            upgrade(packages)
            await upgradeTask?.value
            return packages.map { outcome(upgrades[$0.id]) }
        }, apps: apps, update: { id in
            // Seit dem Klick kann sich der Eintrag geändert haben.
            if let report = updatableApps.first(where: { $0.id == id }) { await update(report) }
            if appUpdates[id] == .waiting { appUpdates[id] = nil }
            return outcome(appUpdates[id])
        }, own: ownUpdate == nil ? nil : { await self.updateSelf() }, postponeOwn: {
            selfUpdate = .failed(LocalText("Noch nicht installiert, denn nach dem Neustart wären die Meldungen zu den anderen Updates weg. Bitte hier einzeln aktualisieren.",
                                           "Not installed yet, because the messages about the other updates would be gone after the restart. Please update here separately."))
        })
    }

    private func outcome(_ state: Upgrade?) -> InstallRun.Outcome {
        if case .failed = state { .failed } else { .installed }
    }

    // MARK: Auswertung

    func isIgnored(_ report: AppReport) -> Bool {
        [.update, .possible].contains(report.status) && ignored[report.id] == report.headline?.latest
    }

    /// Bleibt eine App sieben Tage hinter dem Homebrew-Katalog zurück, zählt sie ebenfalls als Update.
    func isUpdate(_ report: AppReport) -> Bool {
        report.status == .update || Pending.isOverdue(report, in: pending, date: result?.date ?? .now)
    }

    func reports(_ filter: Filter) -> [AppReport] {
        (result?.apps ?? []).filter { report in
            if isExcluded(report) { return filter == .ignored || filter == .all }
            return switch filter {
            case .updates: isUpdate(report) && !isIgnored(report)
            case .current: report.status == .current || report.status == .system
            case .homebrew, .statistics: false
            case .uncheckable: report.status == .uncheckable || report.status == .failed
            case .ignored: isIgnored(report)
            case .all: true
            }
        }
    }

    /// Nur der Homebrew-Katalog meldet eine neuere Version, oder es gibt eine Nachfolge-App. Zählt nicht als Update.
    var possible: [AppReport] {
        (result?.apps ?? []).filter { $0.status == .possible && !isUpdate($0) && !isIgnored($0) && !isExcluded($0) }
    }

    /// „Nicht prüfbar“ und „Homebrew“ erscheinen nur, wenn es dort Einträge gibt.
    var visibleFilters: [Filter] {
        Filter.allCases.filter { filter in
            switch filter {
            case .uncheckable: !reports(filter).isEmpty
            case .homebrew: !brewInstalled.isEmpty || !adoptable.isEmpty
            default: true
            }
        }
    }

    /// Apps, die sich an Homebrew übergeben lassen
    var adoptable: [AppReport] { (result?.apps ?? []).filter { $0.adoptableCask != nil && !isExcluded($0) } }

    var brewInstalled: [BrewItem] { result?.brewInstalled ?? [] }

    var brewItems: [BrewItem] { result?.brew ?? [] }
    /// Fertige Pakete zählen sofort nicht mehr, auch wenn sie noch kurz in der Liste stehen.
    var updateCount: Int { reports(.updates).count { !isUpgraded($0) } + brewItems.count(where: isOpen) }

    func count(_ filter: Filter) -> Int {
        switch filter {
        case .updates: updateCount
        case .homebrew: brewInstalled.count { $0.isOutdated && upgrades[$0.id] != .done }   // wie bei „Updates“: nur, was zu tun ist
        default: reports(filter).count
        }
    }

    /// In dieser Kategorie gibt es etwas zu aktualisieren. Angeheftete Pakete und übersprungene Versionen gehören nicht dazu.
    func hasUpdates(_ filter: Filter) -> Bool {
        switch filter {
        case .updates: updateCount > 0
        case .homebrew: !upgradable.isEmpty
        default: false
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

    func isSelf(_ report: AppReport) -> Bool { report.app.bundleID == AppInventory.ownID }

    /// Stand der Aktualisierung von Appmeister selbst
    private(set) var selfUpdate: Upgrade?

    /// Lädt die neue Version, tauscht die App aus und startet sie neu.
    func updateSelf() async {
        guard selfUpdate != .running else { return }
        guard !isUpgrading, !adoptions.values.contains(.running), !appUpdates.values.contains(.running) else {
            selfUpdate = .failed(LocalText("Ein anderes Update läuft noch. Bitte danach noch einmal versuchen.", "Another update is still running. Please try again afterwards."))
            return
        }
        selfUpdate = .running
        let app = Bundle.main.bundleURL
        do {
            try await SelfUpdate.install(over: app)
            try relaunch(app)
        } catch {
            selfUpdate = .failed((error as? UpdateFailure)?.text ?? LocalText("Bitte Appmeister beenden und neu öffnen, die neue Version ist schon installiert.",
                                                                              "Please quit and reopen Appmeister, the new version is already installed."))
        }
    }

    /// Ein kleiner Hilfsprozess wartet auf das Ende der alten App und öffnet dann die neue.
    private func relaunch(_ app: URL) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", "for i in $(seq 100); do kill -0 \"$1\" 2>/dev/null || break; sleep 0.2; done; exec /usr/bin/open \"$2\"",
                             "sh", String(ProcessInfo.processInfo.processIdentifier), app.path]
        try process.run()
        NSApp.terminate(nil)
    }

    /// Angaben zu neuen Versionen, geladen beim ersten Aufklappen. Der Schlüssel enthält die Version.
    private(set) var notes: [String: Notes] = [:]
    enum Notes { case loading, loaded(ReleaseNotes), none, failed }

    func notesKey(_ report: AppReport) -> String { "\(report.id)|\(report.app.versionKey)|\(report.headline?.latest ?? "")|\(Localization.shared.language)" }

    func isLoadingNotes(_ report: AppReport) -> Bool {
        switch notes[notesKey(report)] {
        case nil, .loading: true
        default: false
        }
    }

    func loadNotes(_ report: AppReport) async {
        let key = notesKey(report)
        switch notes[key] {
        case nil, .failed: break
        default: return
        }
        notes[key] = .loading
        do {
            notes[key] = try await ReleaseNotes.load(for: report, language: Localization.shared.language).map(Notes.loaded) ?? Notes.none
        } catch {
            notes[key] = .failed
        }
    }

    func open(_ report: AppReport) {
        if report.decisive?.source == .appStore, let link = report.decisive?.link, let url = URL(string: link) {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.openApplication(at: URL(filePath: report.app.path), configuration: .init())
        }
    }

    var hasStoreUpdates: Bool { reports(.updates).contains { $0.decisive?.source == .appStore } }

    /// Apple bietet keine Schnittstelle, um Store-Updates zu starten. Auf dieser Seite steht „Alle aktualisieren“.
    func openStoreUpdates() {
        NSWorkspace.shared.open(URL(string: "macappstore://showUpdatesPage")!)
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
        await updateNotificationStatus()
    }

    /// nil, solange der Stand noch nicht abgefragt ist
    private(set) var notificationStatus: UNAuthorizationStatus?

    func updateNotificationStatus() async {
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Meldet nur, was seit dem letzten Scan dazugekommen ist. Nach einem Scan von Hand gilt alles als gesehen.
    private func notify(show: Bool) async {
        let current = reports(.updates).map { (key: "\($0.id)|\($0.headline?.latest ?? "")", name: $0.app.name) }
            + brewItems.filter { !$0.pinned }.map { (key: "\($0.id)|\($0.latest)", name: $0.name) }
        let seen = Set(defaults.stringArray(forKey: "notified") ?? [])
        defaults.set(current.map(\.key), forKey: "notified")
        let names = current.filter { !seen.contains($0.key) }.map(\.name)
        guard show, !names.isEmpty else { return }
        await requestNotifications()
        let content = UNMutableNotificationContent()
        content.title = names.count == 1 ? t("1 neues Update gefunden", "1 new update found") : t("\(names.count) neue Updates gefunden", "\(names.count) new updates found")
        content.body = names.prefix(5).joined(separator: ", ") + (names.count > 5 ? t(" und \(names.count - 5) weitere", " and \(names.count - 5) more") : "")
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
