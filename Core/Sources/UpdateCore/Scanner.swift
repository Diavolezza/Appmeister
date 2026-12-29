import Foundation

public struct Scanner: Sendable {
    let country: String
    /// Pfad der App -> `versionKey`. Solange diese Version installiert ist, wird keine Quelle abgefragt.
    let excluded: [String: String]

    public init(country: String? = nil, excluded: [String: String] = [:]) {
        self.excluded = excluded
        self.country = (country ?? Locale.current.region?.identifier ?? "US").lowercased()
    }

    public func scan(progress: @escaping @Sendable (Double) async -> Void = { _ in }) async -> ScanResult {
        let apps = AppInventory.scan()
        var warnings: [LocalText] = []

        async let catalogTask = Result.capture { try await CaskCatalog.load() }
        async let brewTask = Result.capture {
            guard let brew = Homebrew.executable() else { return [BrewItem]() }
            return try await Homebrew.outdated(brew: brew)
        }
        async let installedTask = Result.capture {
            guard let brew = Homebrew.executable() else { return [BrewItem]() }
            return try await Homebrew.installed(brew: brew)
        }
        let catalogResult = await catalogTask, brewResult = await brewTask, installedResult = await installedTask
        if case .failure(let error) = catalogResult { warnings.append(LocalText("Cask-Katalog nicht erreichbar: \(error)", "Cask catalog not reachable: \(error.text.en)")) }
        if case .failure(let error) = brewResult { warnings.append(LocalText("Homebrew nicht abfragbar: \(error)", "Homebrew could not be queried: \(error.text.en)")) }
        await progress(0.3)

        let catalog = try? catalogResult.get()
        let reports = await check(apps, catalog: catalog, brew: brewResult, progress: progress)
        let tokens = Set(apps.compactMap(\.caskToken))
        let rest = ((try? brewResult.get()) ?? []).filter { !($0.isCask && tokens.contains($0.name)) }
        var packages: [BrewItem]?
        if let installed = try? installedResult.get(), let outdated = try? brewResult.get() {
            packages = Homebrew.merge(installed, outdated: outdated)
        }
        return ScanResult(date: .now, apps: reports, brew: rest, brewInstalled: packages, warnings: warnings,
                          isIncomplete: ScanResult.isIncomplete(reports, catalogLoaded: catalog != nil))
    }

    private func check(_ apps: [InstalledApp], catalog: CaskCatalog?, brew: Result<[BrewItem], SourceError>,
                       progress: @escaping @Sendable (Double) async -> Void) async -> [AppReport] {
        let installedIDs = Set(apps.map(\.bundleID))
        let installedFiles = Set(apps.map { ($0.path as NSString).lastPathComponent.lowercased() })
        return await withTaskGroup(of: AppReport.self) { group in
            var queue = apps.makeIterator()
            for _ in 0..<8 { if let app = queue.next() { group.addTask { await check(app, installedIDs: installedIDs, installedFiles: installedFiles, catalog: catalog, brew: brew) } } }
            var reports: [AppReport] = []
            while let report = await group.next() {
                reports.append(report)
                await progress(0.3 + 0.7 * Double(reports.count) / Double(apps.count))
                if let app = queue.next() { group.addTask { await check(app, installedIDs: installedIDs, installedFiles: installedFiles, catalog: catalog, brew: brew) } }
            }
            return reports.sorted { $0.app.name.localizedStandardCompare($1.app.name) == .orderedAscending }
        }
    }

    private func check(_ app: InstalledApp, installedIDs: Set<String>, installedFiles: Set<String>,
                       catalog: CaskCatalog?, brew: Result<[BrewItem], SourceError>) async -> AppReport {
        guard !app.isSystem, !isExcluded(app) else { return AppReport(app: app, findings: []) }
        var findings: [Finding] = []
        let fromStore = app.hasStoreReceipt || app.iosItemID != nil
        if fromStore { findings.append(await AppStoreSource(country: country, installedIDs: installedIDs).check(app)) }
        if let token = app.caskToken { findings.append(Self.homebrew(app, token: token, outdated: brew)) }
        // Store-Versionen aktualisieren sich nicht über die Adresse des Herstellers.
        if !fromStore {
            if let feed = app.feedURL { findings.append(await SparkleSource.check(app, feed: feed)) }
            if let config = app.electronConfig, let hit = await ElectronSource.check(app, config: config) { findings.append(hit) }
            if let vendor = VendorSource.known[app.bundleID] { findings.append(await vendor.check(app)) }
            if app.bundleID == FusionSource.bundleID { findings.append(await FusionSource.check(app)) }
            if let repo = GitHubSource.known[app.bundleID] { findings.append(await GitHubSource.check(app, repo: repo)) }
        }
        if app.iosItemID == nil {
            if let catalog {
                if let hit = catalog.check(app) { findings.append(hit) }
                if let hit = catalog.successor(of: app, installedFiles: installedFiles) { findings.append(hit) }
            } else if findings.isEmpty {
                findings.append(Finding(source: .caskCatalog, confidence: .low, error: LocalText("Cask-Katalog nicht erreichbar", "Cask catalog not reachable")))
            }
        }
        return AppReport(app: app, findings: findings)
    }

    func isExcluded(_ app: InstalledApp) -> Bool { excluded[app.path] == app.versionKey }

    static func homebrew(_ app: InstalledApp, token: String, outdated: Result<[BrewItem], SourceError>) -> Finding {
        switch outdated {
        case .failure(let error):
            return Finding(source: .homebrew, confidence: .low, error: error.text)
        case .success(let items):
            guard let item = items.first(where: { $0.isCask && $0.name.split(separator: "/").last.map(String.init) == token }) else {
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
