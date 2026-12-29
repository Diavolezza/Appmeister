import Foundation

enum SparkleSource {
    static func check(_ app: InstalledApp, feed: String) async -> Finding {
        do {
            let items = AppcastParser.parse(try await Web.get(feed))
            guard let result = evaluate(items, app: app) else { throw SourceError("Update-Datei enthält keine passende Version", "The update feed contains no suitable version") }
            return result
        } catch {
            return Finding(source: .sparkle, confidence: .low, error: SourceError.text(of: error))
        }
    }

    static func evaluate(_ items: [AppcastItem], app: InstalledApp) -> Finding? {
        // Einträge mit Kanal sind Vorabversionen und werden nur auf Wunsch angeboten.
        let usable = items.filter {
            $0.channel == nil && $0.isForMac && SystemVersion.satisfies($0.minimumSystem ?? "0")
        }
        let versioned = usable.compactMap { item in AppVersion(item.build ?? item.version ?? "").map { (item, $0) } }
        guard let (item, latest) = versioned.max(by: { $0.1 < $1.1 }) else { return nil }
        let installed = (item.build != nil ? app.build : app.version) ?? app.version ?? ""
        guard let current = AppVersion(installed) else { return nil }
        return Finding(source: .sparkle, confidence: .high, latest: item.version ?? item.build, isNewer: latest > current)
    }
}

struct AppcastItem: Equatable {
    var build: String?
    var version: String?
    var channel: String?
    var minimumSystem: String?
    var isForMac = true
}

final class AppcastParser: NSObject, XMLParserDelegate {
    private var items: [AppcastItem] = []
    private var item: AppcastItem?
    private var text = ""

    static func parse(_ data: Data) -> [AppcastItem] {
        let delegate = AppcastParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.items
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        text = ""
        if name == "item" { item = AppcastItem() }
        if name == "enclosure" {
            if let value = attributes["sparkle:version"] { item?.build = value }
            if let value = attributes["sparkle:shortVersionString"] { item?.version = value }
            if let os = attributes["sparkle:os"], os != "macos" { item?.isForMac = false }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "sparkle:version" where !value.isEmpty: item?.build = value
        case "sparkle:shortVersionString" where !value.isEmpty: item?.version = value
        case "sparkle:channel" where !value.isEmpty: item?.channel = value
        case "sparkle:minimumSystemVersion" where !value.isEmpty: item?.minimumSystem = value
        case "item":
            if let item { items.append(item) }
            item = nil
        default: break
        }
    }
}

enum ElectronSource {
    static func check(_ app: InstalledApp, config: [String: String]) async -> Finding? {
        if config["provider"] == "github", let owner = config["owner"], let repo = config["repo"] {
            var result = await GitHubSource.check(app, repo: "\(owner)/\(repo)")
            result.source = .electron
            return result
        }
        guard config["provider"] == "generic", let base = config["url"] else { return nil }
        do {
            let file = (base.hasSuffix("/") ? base : base + "/") + "latest-mac.yml"
            let yaml = SimpleYAML.topLevel(String(decoding: try await Web.get(file), as: UTF8.self))
            guard let latest = yaml["version"], let new = AppVersion(latest),
                  let old = app.version.flatMap({ AppVersion($0) }) else { throw SourceError("Keine Version in latest-mac.yml", "No version in latest-mac.yml") }
            return Finding(source: .electron, confidence: .high, latest: latest, isNewer: new > old)
        } catch {
            return Finding(source: .electron, confidence: .low, error: SourceError.text(of: error))
        }
    }
}

enum GitHubSource {
    /// Apps ohne eigene Update-Adresse, deren Hersteller auf GitHub veröffentlicht
    static let known = [
        "com.archimatetool.editor": "archimatetool/archi.io",
        "vn.evolus.pencil": "evolus/pencil",
    ]

    private struct Release: Decodable { let tag_name: String; let html_url: String }

    static func check(_ app: InstalledApp, repo: String) async -> Finding {
        do {
            let data = try await Web.get("https://api.github.com/repos/\(repo)/releases/latest")
            let release = try JSONDecoder().decode(Release.self, from: data)
            let latest = version(fromTag: release.tag_name)
            guard let new = AppVersion(latest), let old = app.version.flatMap({ AppVersion($0) }) else {
                throw SourceError("Version \(release.tag_name) nicht vergleichbar", "Version \(release.tag_name) cannot be compared")
            }
            return Finding(source: .github, confidence: .high, latest: latest, isNewer: new > old, link: release.html_url)
        } catch {
            return Finding(source: .github, confidence: .low, error: SourceError.text(of: error))
        }
    }

    /// "release_5_12_1" und "v5.12.1" werden zu "5.12.1".
    static func version(fromTag tag: String) -> String {
        let dotted = tag.replacing("_", with: ".")
        return dotted.firstMatch(of: /\d.*/).map { String($0.output) } ?? tag
    }
}
