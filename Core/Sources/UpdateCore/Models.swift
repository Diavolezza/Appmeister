import Foundation

public enum UpdateSource: String, Codable, Sendable, CaseIterable {
    case appStore, homebrew, sparkle, electron, github, vendor, caskCatalog

    public var label: LocalText {
        switch self {
        case .appStore: "App Store"
        case .homebrew: "Homebrew"
        case .sparkle: "Sparkle"
        case .electron: "Electron"
        case .github: "GitHub"
        case .vendor: LocalText("Hersteller", "Vendor")
        case .caskCatalog: LocalText("Homebrew-Katalog", "Homebrew catalog")
        }
    }
}

public enum Confidence: Int, Codable, Sendable, Comparable {
    case low, medium, high
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var label: LocalText {
        switch self {
        case .high: LocalText("sicher", "certain")
        case .medium: LocalText("wahrscheinlich", "likely")
        case .low: LocalText("unsicher", "uncertain")
        }
    }
}

public struct InstalledApp: Codable, Sendable, Identifiable, Hashable {
    public var id: String { path }
    public var path: String
    public var name: String
    public var bundleID: String
    public var version: String?
    public var build: String?
    public var hasStoreReceipt = false
    /// Store-ID bei iPhone- und iPad-Apps auf dem Mac
    public var iosItemID: Int?
    public var feedURL: String?
    public var electronConfig: [String: String]?
    /// Token, wenn die App über Homebrew installiert ist
    public var caskToken: String?
    public var isSystem = false

    /// Kennzeichnet genau diese installierte Version, auch wenn sich nur die Buildnummer ändert
    public var versionKey: String { "\(version ?? "")|\(build ?? "")" }

    public init(path: String, name: String, bundleID: String, version: String?, build: String?) {
        self.path = path; self.name = name; self.bundleID = bundleID
        self.version = version; self.build = build
    }
}

/// Antwort einer einzelnen Quelle zu einer App
public struct Finding: Codable, Sendable, Hashable {
    public var source: UpdateSource
    public var confidence: Confidence
    public var latest: String?
    public var isNewer: Bool
    public var note: LocalText?
    public var error: LocalText?
    public var link: String?
    /// Der Hersteller hat eine eigenständige neue App veröffentlicht, die alte bleibt daneben bestehen.
    public var isSuccessor: Bool?
    /// Kanal einer Vorabversion, zum Beispiel „beta“
    public var channel: String?

    public init(source: UpdateSource, confidence: Confidence, latest: String? = nil, isNewer: Bool = false,
                note: LocalText? = nil, error: LocalText? = nil, link: String? = nil) {
        self.source = source; self.confidence = confidence; self.latest = latest; self.isNewer = isNewer
        self.note = note; self.error = error; self.link = link
    }
}

public enum AppStatus: String, Codable, Sendable {
    /// `possible`: Nur der Homebrew-Katalog meldet eine neuere Version. Hersteller verteilen Updates oft in Etappen,
    /// deshalb kann die App selbst noch keines anbieten.
    case update, possible, current, system, uncheckable, failed
}

public struct AppReport: Codable, Sendable, Identifiable, Hashable {
    public var id: String { app.path }
    public var app: InstalledApp
    public var findings: [Finding]
    /// Cask, dem sich die App übergeben lässt. Danach kann Homebrew sie aktualisieren.
    public var adoptableCask: String?

    public init(app: InstalledApp, findings: [Finding]) {
        self.app = app
        self.findings = findings
    }

    /// Die verlässlichste Quelle, die geantwortet hat. Die Reihenfolge steht in `UpdateSource`.
    public var decisive: Finding? {
        for source in UpdateSource.allCases {
            if let hit = findings.first(where: { $0.source == source && $0.error == nil && $0.isSuccessor != true }) { return hit }
        }
        return nil
    }

    /// Hinweis auf eine neue eigenständige App desselben Herstellers
    public var successor: Finding? { findings.first { $0.isSuccessor == true } }

    /// Die Angabe, die in der Liste steht
    public var headline: Finding? {
        guard let decisive else { return successor }
        return decisive.isNewer ? decisive : successor ?? decisive
    }

    /// Nur der Katalog meldet eine neuere Version. Hinweise auf Nachfolge-Apps gehören nicht dazu.
    public var isCatalogOnly: Bool { status == .possible && decisive?.isNewer == true }

    /// Grund, warum „aktuell“ nicht sicher ist: Der Katalog ist älter als die installierte Version oder passt nur dem Namen nach.
    public var doubt: LocalText? {
        guard status == .current, let decisive, decisive.source == .caskCatalog else { return nil }
        return decisive.note
    }

    public var status: AppStatus {
        if app.isSystem { return .system }
        if let decisive { 
            guard decisive.isNewer else { return successor == nil ? .current : .possible }
            return decisive.source == .caskCatalog ? .possible : .update
        }
        if successor != nil { return .possible }
        return findings.isEmpty ? .uncheckable : .failed
    }
}

public struct BrewItem: Codable, Sendable, Identifiable, Hashable {
    public var id: String { (isCask ? "cask/" : "formula/") + name }
    public var name: String
    public var installed: String
    public var latest: String
    public var isCask: Bool
    public var pinned: Bool
    public var isOutdated: Bool { installed != latest }
    /// Name ohne den Tap, der manchmal davorsteht
    public var token: String { name.split(separator: "/").last.map(String.init) ?? name }
}

public struct ScanResult: Codable, Sendable {
    public var date: Date
    public var apps: [AppReport]
    /// Veraltete Formeln sowie Casks, die keine App im Programme-Ordner haben
    public var brew: [BrewItem]
    /// Alle installierten Formeln und Casks. Fehlt in Ergebnissen älterer Programmversionen und nach einem Fehler.
    public var brewInstalled: [BrewItem]?
    public var warnings: [LocalText]
    /// Der Katalog oder die meisten Quellen waren nicht erreichbar, meist wegen fehlender Verbindung.
    public var isIncomplete: Bool?

    static func isIncomplete(_ apps: [AppReport], catalogLoaded: Bool) -> Bool {
        let checked = apps.filter { !$0.findings.isEmpty }
        return !catalogLoaded || checked.filter { $0.status == .failed }.count * 2 > checked.count
    }
}
