import Foundation

public struct Scanner: Sendable {
    let country: String
    /// Pfad der App -> `versionKey`. Solange diese Version installiert ist, wird keine Quelle abgefragt.
    let excluded: [String: String]

    public init(country: String? = nil, excluded: [String: String] = [:]) {
        self.excluded = excluded
        self.country = (country ?? Locale.current.region?.identifier ?? "US").lowercased()
    }

    /// `refreshSources`: für einen Scan von Hand, damit neu aufgenommene Apps sofort erkannt werden
    public func scan(refreshSources: Bool = false, progress: @escaping @Sendable (Double) async -> Void = { _ in }) async -> ScanResult {
        let apps = AppInventory.scan()
        var warnings: [LocalText] = []

        async let catalogTask = Result.capture { try await CaskCatalog.load(maxAge: 3600) }
        async let brewTask = brewState()
        async let sourceTask = SourceList.load(refresh: refreshSources)
        let catalogResult = await catalogTask, (brewResult, installedResult) = await brewTask
        if case .failure(let error) = catalogResult { warnings.append(LocalText("Cask-Katalog nicht erreichbar: \(error)", "Cask catalog not reachable: \(error.text.en)")) }
        if case .failure(let error) = brewResult { warnings.append(LocalText("Homebrew nicht abfragbar: \(error)", "Homebrew could not be queried: \(error.text.en)")) }
        await progress(0.3)

        let catalog = try? catalogResult.get()
        let reports = await check(apps, known: apps, catalog: catalog, brew: brewResult, sources: await sourceTask, progress: progress)
        let packages = Self.packages(apps, outdated: brewResult, installed: installedResult)
        return ScanResult(date: .now, apps: reports, brew: packages?.brew ?? [], brewInstalled: packages?.installed, warnings: warnings,
                          isIncomplete: ScanResult.isIncomplete(reports, catalogLoaded: catalog != nil))
    }

    // MARK: Einzelne Einträge auffrischen

    /// Apps, deren installierte Version sich seit dem Scan geändert hat
    public static func changed(_ reports: [AppReport]) -> [InstalledApp] {
        reports.compactMap { report in
            guard var app = AppInventory.read(report.app.path), app.versionKey != report.app.versionKey else { return nil }
            app.caskToken = report.app.caskToken
            return app
        }
    }

    /// Fragt die Quellen nur für diese Apps neu ab, der Katalog vom letzten Scan genügt dafür. `known` sind alle Apps des letzten Scans.
    public func recheck(_ apps: [InstalledApp], known: [InstalledApp]) async -> [AppReport] {
        async let catalogTask = Result.capture { try await CaskCatalog.load(maxAge: 48 * 3600) }
        async let sourceTask = SourceList.load()
        let brew = apps.contains { $0.caskToken != nil } ? await brewState().outdated : .success([])
        return await check(apps, known: known, catalog: try? catalogTask.get(), brew: brew, sources: await sourceTask, progress: { _ in })
    }

    /// Liefert die Fehlermeldung oder nil, wenn alles geklappt hat
    public func upgrade(_ item: BrewItem) async -> LocalText? {
        let result = await Result.capture {
            guard let brew = Homebrew.executable() else { throw SourceError("Homebrew nicht gefunden", "Homebrew not found") }
            try await Homebrew.upgrade(item, brew: brew)
        }
        if case .failure(let error) = result { return error.text }
        return nil
    }

    /// Übergibt eine vorhandene App an Homebrew. Liefert die Fehlermeldung oder nil, wenn alles geklappt hat.
    public func adopt(cask: String) async -> LocalText? {
        let result = await Result.capture {
            guard let brew = Homebrew.executable() else { throw SourceError("Homebrew nicht gefunden", "Homebrew not found") }
            try await Homebrew.adopt(cask, brew: brew)
        }
        if case .failure(let error) = result { return error.text }
        return nil
    }

    /// Stand der Homebrew-Pakete ohne die übrigen Quellen, nil nach einem Fehler
    public func packages(_ apps: [InstalledApp]) async -> (brew: [BrewItem], installed: [BrewItem])? {
        let state = await brewState()
        return Self.packages(apps, outdated: state.outdated, installed: state.installed)
    }

    private typealias BrewResult = Result<[BrewItem], SourceError>

    private func brewState() async -> (outdated: BrewResult, installed: BrewResult) {
        guard let brew = Homebrew.executable() else { return (.success([]), .success([])) }
        async let outdated = Result.capture { try await Homebrew.outdated(brew: brew) }
        async let installed = Result.capture { try await Homebrew.installed(brew: brew) }
        return await (outdated, installed)
    }

    private static func packages(_ apps: [InstalledApp], outdated: BrewResult, installed: BrewResult) -> (brew: [BrewItem], installed: [BrewItem])? {
        guard let outdated = try? outdated.get(), let installed = try? installed.get() else { return nil }
        let tokens = Set(apps.compactMap(\.caskToken))
        return (outdated.filter { !($0.isCask && tokens.contains($0.token)) }, Homebrew.merge(installed, outdated: outdated))
    }

    private func check(_ apps: [InstalledApp], known: [InstalledApp], catalog: CaskCatalog?, brew: Result<[BrewItem], SourceError>,
                       sources: SourceList, progress: @escaping @Sendable (Double) async -> Void) async -> [AppReport] {
        let installedIDs = Set(known.map(\.bundleID))
        let installedFiles = Set(known.map { ($0.path as NSString).lastPathComponent.lowercased() })
        return await withTaskGroup(of: AppReport.self) { group in
            var queue = apps.makeIterator()
            for _ in 0..<8 { if let app = queue.next() { group.addTask { await check(app, installedIDs: installedIDs, installedFiles: installedFiles, catalog: catalog, brew: brew, sources: sources) } } }
            var reports: [AppReport] = []
            while let report = await group.next() {
                reports.append(report)
                await progress(0.3 + 0.7 * Double(reports.count) / Double(apps.count))
                if let app = queue.next() { group.addTask { await check(app, installedIDs: installedIDs, installedFiles: installedFiles, catalog: catalog, brew: brew, sources: sources) } }
            }
            return reports.sorted { $0.app.name.localizedStandardCompare($1.app.name) == .orderedAscending }
        }
    }

    private func check(_ app: InstalledApp, installedIDs: Set<String>, installedFiles: Set<String>,
                       catalog: CaskCatalog?, brew: Result<[BrewItem], SourceError>, sources: SourceList) async -> AppReport {
        guard !app.isSystem, !isExcluded(app) else { return AppReport(app: app, findings: []) }
        var findings: [Finding] = []
        let fromStore = app.hasStoreReceipt || app.iosItemID != nil
        if fromStore { findings.append(await AppStoreSource(country: country, installedIDs: installedIDs).check(app)) }
        if let token = app.caskToken { findings.append(Self.homebrew(app, token: token, outdated: brew)) }
        // Store-Versionen aktualisieren sich nicht über die Adresse des Herstellers.
        if !fromStore {
            if let feed = app.feedURL { findings.append(await SparkleSource.check(app, feed: feed)) }
            if let config = app.electronConfig, let hit = await ElectronSource.check(app, config: config) { findings.append(hit) }
            if let entry = sources[app] { findings.append(await entry.check(app)) }
            if app.bundleID == FusionSource.bundleID { findings.append(await FusionSource.check(app)) }
        }
        if app.iosItemID == nil {
            if let catalog {
                if let hit = catalog.check(app) { findings.append(hit) }
                if let hit = catalog.successor(of: app, installedFiles: installedFiles) { findings.append(hit) }
            } else if findings.isEmpty {
                findings.append(Finding(source: .caskCatalog, confidence: .low, error: LocalText("Cask-Katalog nicht erreichbar", "Cask catalog not reachable")))
            }
        }
        var report = AppReport(app: app, findings: findings)
        if !fromStore, app.caskToken == nil, app.path.hasPrefix("/Applications/"), Homebrew.executable() != nil {
            report.adoptableCask = catalog?.adoptable(app)
        }
        return report
    }

    func isExcluded(_ app: InstalledApp) -> Bool { excluded[app.path] == app.versionKey }

    static func homebrew(_ app: InstalledApp, token: String, outdated: Result<[BrewItem], SourceError>) -> Finding {
        switch outdated {
        case .failure(let error):
            return Finding(source: .homebrew, confidence: .low, error: error.text)
        case .success(let items):
            guard let item = items.first(where: { $0.isCask && $0.token == token }) else {
                return Finding(source: .homebrew, confidence: .high, latest: app.version)
            }
            // Hat sich die App selbst aktualisiert, ist nur der Eintrag bei Homebrew veraltet, nicht die App.
            let newer = VersionCheck.caskIsNewer(cask: item.latest, version: app.version, build: app.build) ?? true
            let latest = item.latest.split(separator: ",").first.map(String.init)
            return Finding(source: .homebrew, confidence: .high, latest: latest, isNewer: newer)
        }
    }
}

extension Result where Failure == SourceError, Success: Sendable {
    static func capture(_ body: @Sendable () async throws -> Success) async -> Self {
        do { return .success(try await body()) }
        catch let error as SourceError { return .failure(error) }
        catch { return .failure(SourceError(error.localizedDescription)) }
    }
}
