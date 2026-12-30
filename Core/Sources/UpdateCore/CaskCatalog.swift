import Foundation

struct CaskEntry: Sendable {
    var token: String
    var version: String
    var homepage: String?
    var names: Set<String>
    var appNames: Set<String>
    /// Kennungen aus den Deinstallationsregeln: starker Beleg
    var uninstallIDs: Set<String>
    /// Dateinamen aus den Aufräumregeln: schwacher Beleg, weil auch fremde Kennungen vorkommen
    var zapNames: Set<String>
    var updatesItself = false
    /// Homebrew würde weitere Pakete mitinstallieren, bei Godot_mono zum Beispiel das .NET SDK.
    var needsOtherPackages = false
}

/// Der öffentliche Katalog aller Homebrew-Casks. Er hilft auch bei Apps, die ohne Homebrew installiert wurden.
struct CaskCatalog: Sendable {
    private let entries: [CaskEntry]
    private let index: [String: [Int]]

    /// Der Katalog hat gepackt gut 2 MB. Er wird nur neu geladen, wenn er sich geändert hat.
    static func load(maxAge: TimeInterval) async throws -> CaskCatalog {
        try CaskCatalog(json: await Web.cached("https://formulae.brew.sh/api/cask.json", file: "cask.json", maxAge: maxAge))
    }

    init(json: Data) throws {
        guard let list = try JSONSerialization.jsonObject(with: json) as? [Any] else {
            throw SourceError("Cask-Katalog nicht lesbar", "Cask catalog not readable")
        }
        entries = Self.maps(list).compactMap(Self.entry)
        var index: [String: [Int]] = [:]
        for (i, entry) in entries.enumerated() {
            let keys = entry.names.union(entry.appNames).union(entry.uninstallIDs).union(entry.zapNames)
            for key in keys { index[key, default: []].append(i) }
        }
        self.index = index
    }

    func match(_ app: InstalledApp) -> (entry: CaskEntry, confidence: Confidence)? {
        let id = app.bundleID.lowercased()
        let file = (app.path as NSString).lastPathComponent.lowercased()
        let name = Self.normalize(app.name)
        var best: (entry: CaskEntry, score: Int, byID: Bool)?
        for i in Set([id, file, name].flatMap { index[$0] ?? [] }) {
            let entry = entries[i]
            let strong = entry.uninstallIDs.contains(id), weak = entry.zapNames.contains(id)
            // Heißt die App im Katalog anders (SilentKnight3.app), ist es ein Nachfolger und kein Update.
            if !strong, !entry.appNames.isEmpty, !entry.appNames.contains(file) { continue }
            var score = (strong ? 8 : 0) + (weak ? 4 : 0)
            score += entry.appNames.contains(file) ? 6 : 0
            score += entry.names.contains(name) ? 4 : 0
            score -= entry.token.contains("@") ? 1 : 0
            guard score >= 5 else { continue }
            let better = best.map { score > $0.score || (score == $0.score && entry.token.count < $0.entry.token.count) } ?? true
            if better { best = (entry, score, strong || weak) }
        }
        return best.map { ($0.entry, $0.byID ? .medium : .low) }
    }

    /// Cask, der genau die installierte Version enthält. Apps, die sich selbst aktualisieren, haben davon keinen Nutzen.
    func adoptable(_ app: InstalledApp) -> String? {
        let file = (app.path as NSString).lastPathComponent.lowercased()
        // Gibt es mehrere Casks mit demselben Dateinamen (Eclipse), bleibt offen, welcher der richtige ist.
        let candidates = Set(index[file] ?? []).map { entries[$0] }.filter { $0.appNames.contains(file) && !$0.token.contains("@") }
        guard let entry = match(app)?.entry, candidates.map(\.token) == [entry.token], !entry.updatesItself, !entry.needsOtherPackages,
              entry.version.split(separator: ",").first.map(String.init) == app.version else { return nil }
        return entry.token
    }

    /// Findet eine neuere App desselben Herstellers mit anderem Dateinamen, etwa SilentKnight3.app zu SilentKnight.app.
    func successor(of app: InstalledApp, installedFiles: Set<String>) -> Finding? {
        let id = app.bundleID.lowercased()
        let file = (app.path as NSString).lastPathComponent.lowercased()
        let name = Self.normalize(app.name)
        guard let old = app.version.flatMap({ AppVersion($0) }) else { return nil }
        for entry in (index[id] ?? []).map({ entries[$0] }) {
            guard entry.zapNames.contains(id), !entry.uninstallIDs.contains(id), entry.names.contains(name),
                  !entry.appNames.isEmpty, !entry.appNames.contains(file),
                  entry.appNames.isDisjoint(with: installedFiles),
                  let latest = entry.version.split(separator: ",").first.map(String.init),
                  let new = AppVersion(latest), new.components[0] > old.components[0] else { continue }
            var result = Finding(source: .caskCatalog, confidence: .medium, latest: latest,
                                 note: LocalText("Eigenständige neue App. Die installierte bleibt daneben bestehen.", "Separate new app. The installed one stays alongside it."), link: entry.homepage)
            result.isSuccessor = true
            return result
        }
        return nil
    }

    func check(_ app: InstalledApp) -> Finding? {
        guard let (entry, confidence) = match(app),
              let newer = VersionCheck.caskIsNewer(cask: entry.version, version: app.version, build: app.build) else { return nil }
        let latest = entry.version.split(separator: ",").first.map(String.init) ?? entry.version
        var result = Finding(source: .caskCatalog, confidence: confidence, latest: latest, isNewer: newer, link: entry.homepage)
        if confidence == .low { result.note = LocalText("Nur über den Namen zugeordnet (\(entry.token))", "Matched by name only (\(entry.token))") }
        if !newer, let l = AppVersion(latest), let v = app.version.flatMap({ AppVersion($0) }), v > l,
           v.components.count <= l.components.count {
            result.note = LocalText("Der Katalog ist älter als die installierte Version", "The catalog is older than the installed version")
        }
        return result
    }

    /// Casks, deren Version mehr Stellen hat als die der App: "iStatMenus7.50.3.zip" enthält die App 7.50.
    private static let versionDepth = ["istat-menus": 2]

    static func normalize(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private static func entry(_ raw: [String: Any]) -> CaskEntry? {
        guard let token = raw["token"] as? String, var version = raw["version"] as? String, version != "latest",
              raw["disabled"] as? Bool != true else { return nil }
        if let depth = versionDepth[token] { version = version.split(separator: ".").prefix(depth).joined(separator: ".") }
        var entry = CaskEntry(token: token, version: version, homepage: raw["homepage"] as? String,
                              names: [normalize(token)], appNames: [], uninstallIDs: [], zapNames: [])
        let needs = raw["depends_on"] as? [String: Any] ?? [:]
        entry.needsOtherPackages = !strings(needs["cask"]).isEmpty || !strings(needs["formula"]).isEmpty
        entry.updatesItself = raw["auto_updates"] as? Bool == true
        for name in strings(raw["name"]) { entry.names.insert(normalize(name)) }
        for artifact in maps(raw["artifacts"]) {
            if let apps = artifact["app"] {
                for text in strings(apps) + strings(artifact["target"]) where text.hasSuffix(".app") {
                    entry.appNames.insert((text as NSString).lastPathComponent.lowercased())
                }
            }
            for rule in maps(artifact["uninstall"]) {
                for key in ["quit", "signal", "pkgutil", "launchctl"] {
                    // „io.balena.etcher.*“ steht für die App und ihre Hilfsprogramme.
                    for text in strings(rule[key]) where text.contains(".") { entry.uninstallIDs.insert(text.lowercased().replacing(/\.\*$/, with: "")) }
                }
                for text in strings(rule["delete"]) where text.hasSuffix(".app") {
                    entry.appNames.insert((text as NSString).lastPathComponent.lowercased())
                }
            }
            for rule in maps(artifact["zap"]) {
                for text in strings(rule["trash"]) + strings(rule["delete"]) {
                    var file = (text as NSString).lastPathComponent.lowercased()
                    for ending in ["*", ".sfl", ".plist", ".savedstate", ".binarycookies"] where file.hasSuffix(ending) {
                        file.removeLast(ending.count)
                    }
                    if file.contains(".") { entry.zapNames.insert(file) }
                }
            }
        }
        return entry
    }

    /// Einträge anderer Art werden übergangen, ein einzelner Eintrag darf auch ohne Liste stehen.
    private static func maps(_ value: Any?) -> [[String: Any]] {
        (value as? [Any])?.compactMap { $0 as? [String: Any] } ?? (value as? [String: Any]).map { [$0] } ?? []
    }

    private static func strings(_ value: Any?) -> [String] {
        switch value {
        case let text as String: [text]
        case let list as [Any]: list.flatMap { strings($0) }
        case let map as [String: Any]: map.values.flatMap { strings($0) }
        default: []
        }
    }
}
