import Foundation

/// Apps ohne eigene Update-Adresse. Die Liste liegt im Repository und gilt damit ohne neue Programmversion.
struct SourceList: Sendable {
    enum Entry: Sendable {
        case vendor(VendorSource), sparkle(String), github(String)

        func check(_ app: InstalledApp) async -> Finding {
            switch self {
            case .vendor(let source): await source.check(app)
            case .sparkle(let feed): await SparkleSource.check(app, feed: feed)
            case .github(let repo): await GitHubSource.check(app, repo: repo)
            }
        }
    }

    /// Kennung der App -> Quelle
    let apps: [String: Entry]

    subscript(_ app: InstalledApp) -> Entry? {
        app.bundleID == AppInventory.ownID ? .github(AppInventory.ownRepository) : apps[app.bundleID]
    }

    static let file = Bundle.module.url(forResource: "sources", withExtension: "json")
    /// Die mitgelieferte Liste, falls GitHub nicht erreichbar ist
    static let bundled = file.flatMap { try? SourceList(json: Data(contentsOf: $0)) } ?? SourceList(apps: [:])
    private static let address = "https://raw.githubusercontent.com/Diavolezza/Appmeister/main/Core/Sources/UpdateCore/Resources/sources.json"

    /// Von allein höchstens eine Anfrage am Tag. 20 Stunden, damit der tägliche Scan nicht knapp vor Ablauf liegt.
    /// Mit `refresh` wird immer nachgefragt, übertragen wird die Liste auch dann nur nach einer Änderung.
    static func load(refresh: Bool = false) async -> SourceList {
        for maxAge in [refresh ? 0 : 72_000, TimeInterval.infinity] {   // Ohne Verbindung gilt die vorige Kopie weiter.
            if let list = try? SourceList(json: await Web.cached(address, file: "sources.json", maxAge: maxAge)) { return list }
        }
        return bundled
    }

    private init(apps: [String: Entry]) { self.apps = apps }

    /// Einträge, die diese Programmversion nicht versteht, werden übergangen. Die übrigen gelten weiter.
    init(json: Data) throws {
        struct Failable: Decodable {
            let raw: Raw?
            init(from decoder: Decoder) { raw = try? Raw(from: decoder) }
        }
        struct Document: Decodable { let apps: [String: Failable] }
        apps = try JSONDecoder().decode(Document.self, from: json).apps.compactMapValues { $0.raw?.entry }
    }

    private struct Raw: Decodable {
        var url: String?
        var pattern: String?
        var feed: String?
        var github: String?
        var confidence: String?
        var note: LocalText?
        var link: String?

        var entry: Entry? {
            if let github { return github.wholeMatch(of: /[\w.-]+\/[\w.-]+/) == nil ? nil : .github(github) }
            if let feed { return feed.hasPrefix("https://") ? .sparkle(feed) : nil }
            guard let url, url.hasPrefix("https://"), let pattern, (try? Regex(pattern, as: (Substring, Substring).self)) != nil else { return nil }
            let level: Confidence = switch confidence {
            case nil, "high": .high
            case "medium": .medium
            default: .low
            }
            return .vendor(VendorSource(url: url, pattern: pattern, confidence: level, note: note, link: link))
        }
    }
}
