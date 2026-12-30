import Foundation

/// Angaben des Herstellers zu den Änderungen seit der installierten Version
public struct ReleaseNotes: Sendable, Equatable {
    /// Leer, wenn es nur eine Seite gibt, deren Text sich nicht lesen lässt
    public var text: String
    /// Seite mit dem vollständigen Text
    public var link: URL?
    public var isTruncated = false

    /// Die Quelle, bei der es solche Angaben gibt. Der Homebrew-Katalog und die Seiten der Hersteller enthalten nur die Version.
    static func source(for report: AppReport) -> Finding? {
        report.findings.first { finding in
            guard finding.isNewer, finding.error == nil, finding.isSuccessor != true else { return false }
            return switch finding.source {
            case .appStore: storeID(finding) != nil
            case .sparkle: true
            case .github, .electron: repository(finding) != nil
            default: false
            }
        }
    }

    public static func isAvailable(for report: AppReport) -> Bool { source(for: report) != nil }

    /// Wird erst auf Wunsch geladen, nicht beim Scan. nil, wenn der Hersteller nichts angibt.
    public static func load(for report: AppReport, language: Language, country: String? = nil) async throws -> ReleaseNotes? {
        guard let finding = source(for: report), let latest = finding.latest else { return nil }
        let installed = report.app.version
        switch finding.source {
        case .appStore:
            guard let id = storeID(finding) else { return nil }
            let region = (country ?? Locale.current.region?.identifier ?? "US").lowercased()
            return try await AppStoreSource(country: region).releaseNotes(id, version: latest).flatMap { make($0) }
        case .sparkle:
            guard let feed = report.app.feedURL else { return nil }
            return try await SparkleSource.releaseNotes(report.app, feed: feed, language: language)
        default:
            guard let repo = repository(finding), let installed else { return nil }
            return try await GitHubSource.releaseNotes(repo, installed: installed, language: language)
        }
    }

    private static func storeID(_ finding: Finding) -> Int? {
        finding.link?.firstMatch(of: /\/id([0-9]+)$/).flatMap { Int($0.1) }
    }

    private static func repository(_ finding: Finding) -> String? {
        finding.link?.firstMatch(of: /^https:\/\/github\.com\/([\w.-]+\/[\w.-]+)\/releases\//).map { String($0.1) }
    }

    // MARK: Aufbereitung

    static let limit = 1500

    static func make(_ raw: String, link: URL? = nil) -> ReleaseNotes? {
        let text = raw.replacing("\r\n", with: "\n").replacing("\r", with: "\n").replacing(/[ \t]+\n/, with: "\n").replacing(/\n{3,}/, with: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        guard text.count > limit else { return ReleaseNotes(text: text, link: link) }
        let head = text.prefix(limit)
        let end = head.lastIndex(of: "\n") ?? head.lastIndex(of: " ") ?? head.endIndex
        return ReleaseNotes(text: head[..<end].trimmingCharacters(in: .whitespacesAndNewlines), link: link, isTruncated: true)
    }

    /// Manche Seiten führen alle Versionen auf. Ab der Überschrift der installierten Version ist alles bekannt.
    static func cut(_ text: String, at installed: String?) -> String {
        guard let installed, installed.contains(".") else { return text }
        var kept: [Substring] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let isHeading = line.count < 80 && line.split { !($0.isNumber || $0 == ".") }.contains { $0 == installed }
            if isHeading, kept.contains(where: { !$0.allSatisfy(\.isWhitespace) }) { break }
            kept.append(line)
        }
        return kept.joined(separator: "\n")
    }

    /// Einfache Umwandlung in Text. `NSAttributedString` würde Bilder und Skripte der Seite nachladen.
    static func plain(html: String) -> String {
        var text = html.replacing(/(?is)<!--.*?-->|<(script|style|head|title)\b.*?<\/\1\s*>/, with: "")
        text = text.replacing(/\s+/, with: " ")
        text = text.replacing(/(?i)\s*<li\b[^>]*>\s*(?:<p\b[^>]*>)?/, with: "\n• ")
        text = text.replacing(/(?i)\s*<h[1-6]\b[^>]*>\s*/, with: "\n\n")
        text = text.replacing(/(?i)\s*<(?:br|\/?p|\/?div|\/?tr|\/?ul|\/?ol|\/h[1-6]|\/li|\/?section|\/?article|hr)\b[^>]*>\s*/, with: "\n")
        text = text.replacing(/(?i)<\/(?:span|a|small|time)>(?=<(?:span|a|small|time)\b)/, with: " ").replacing(/<[^>]*>/, with: "")
        return decode(text).split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0 != "•" }.joined(separator: "\n")
            .replacing(/\n{2,}(?=•)/, with: "\n")
    }

    static func plain(markdown: String) -> String {
        var text = markdown.replacing("\r\n", with: "\n").replacing("\r", with: "\n").replacing(/(?s)<!--.*?-->/, with: "")
        text = text.replacing(/!\[[^\]]*\]\([^)]*\)/, with: "")
        text = text.replacing(/\[([^\]]+)\]\([^)]*\)/) { $0.1 }
        text = text.replacing(/<\/?[a-zA-Z][^>]*>/, with: "").replacing(/\*\*|__|`/, with: "")
        return decode(text).split(separator: "\n", omittingEmptySubsequences: false).map { line in
            String(line).replacing(/^#{1,6}\s+/, with: "").replacing(/^(\s*)[-*+]\s+/) { "\($0.1)• " }
        }.joined(separator: "\n")
    }

    private static let entities = ["lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "auml": "ä", "ouml": "ö", "uuml": "ü",
                                   "Auml": "Ä", "Ouml": "Ö", "Uuml": "Ü", "szlig": "ß", "eacute": "é", "bull": "•", "hellip": "…",
                                   "ndash": "–", "mdash": "—", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "copy": "©", "amp": "&"]

    private static func decode(_ text: String) -> String {
        text.replacing(/&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);/) { match in
            let name = match.1
            if name.hasPrefix("#") {
                let code = name.hasPrefix("#x") ? UInt32(name.dropFirst(2), radix: 16) : UInt32(name.dropFirst())
                return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? String(match.0)
            }
            return entities[String(name)] ?? String(match.0)
        }
    }
}

extension AppStoreSource {
    private struct NotesResponse: Decodable {
        struct Entry: Decodable { let version: String; let releaseNotes: String? }
        let results: [Entry]
    }

    func releaseNotes(_ id: Int, version: String) async throws -> String? {
        for region in country == "us" ? ["us"] : [country, "us"] {
            let data = try await Web.get("https://itunes.apple.com/lookup?id=\(id)&country=\(region)")
            guard let entry = try JSONDecoder().decode(NotesResponse.self, from: data).results.first else { continue }
            if entry.version == version { return entry.releaseNotes }
            // Bei Apps für iPhone und Mac gilt die Abfrage fürs iPhone, der Text für den Mac steht auf der Seite.
            let page = try await Web.get("https://apps.apple.com/\(region)/app/id\(id)?platform=mac")
            return Self.releaseNotes(inPage: String(decoding: page, as: UTF8.self), version: version)
        }
        return nil
    }

    static func releaseNotes(inPage html: String, version: String) -> String? {
        for match in html.matches(of: /"text":("(?:[^"\\]|\\.)*")[^{}]{0,200}?"primarySubtitle":"Version ([0-9][^"]*)"/) where match.2 == version {
            return try? JSONDecoder().decode(String.self, from: Data(match.1.utf8))
        }
        return nil
    }
}

extension SparkleSource {
    static func releaseNotes(_ app: InstalledApp, feed: String, language: Language) async throws -> ReleaseNotes? {
        let newer = newer(AppcastParser.parse(try await Web.get(feed)), app: app)
        guard let newest = newer.first else { return nil }
        // Enthält der Text schon mehrere Versionen, würden sich die Angaben wiederholen.
        let parts = AppcastItem.pick(newest.notes, language)?.contains("data-sparkle-version") == true ? [newest] : Array(newer.prefix(3))
        let texts = parts.compactMap { item -> String? in
            guard let notes = AppcastItem.pick(item.notes, language), URL(string: notes)?.scheme == nil else { return nil }
            let text = ReleaseNotes.plain(html: notes).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return parts.count > 1 ? "\(item.version ?? item.build ?? "")\n\(text)" : text
        }
        let link = (AppcastItem.pick(newest.notesLinks, language) ?? AppcastItem.pick(newest.notes, language).flatMap { $0.hasPrefix("http") ? $0 : nil })
            .flatMap { URL(string: $0.replacing(/^http:/, with: "https:")) }.flatMap { $0.scheme == "https" ? $0 : nil }
        if !texts.isEmpty { return ReleaseNotes.make(texts.joined(separator: "\n\n"), link: link) }
        guard let link else { return nil }
        // Manche Seiten entstehen erst durch Skripte im Browser. Dann bleibt nur der Link.
        return page(String(decoding: try await Web.get(link.absoluteString), as: UTF8.self), link: link, installed: app.version)
            ?? ReleaseNotes(text: "", link: link)
    }

    static func page(_ content: String, link: URL, installed: String?) -> ReleaseNotes? {
        var content = content
        // Bei „…#version-4.2“ beginnt der passende Teil erst an dieser Stelle.
        if let anchor = link.fragment(), !anchor.isEmpty,
           let start = content.range(of: "id=\"\(anchor)\"") ?? content.range(of: "name=\"\(anchor)\""),
           let tag = content[..<start.lowerBound].lastIndex(of: "<") { content = String(content[tag...]) }
        let isHTML = content.contains(/(?i)<(?:html|body|p|ul|li|div|h[1-6]|br)\b/)
        return ReleaseNotes.make(ReleaseNotes.cut(isHTML ? ReleaseNotes.plain(html: content) : content, at: installed), link: link)
    }
}

extension GitHubSource {
    struct Notes: Decodable {
        let tag_name: String
        let body: String?
        let prerelease: Bool
        let draft: Bool
    }

    static func releaseNotes(_ repo: String, installed: String, language: Language) async throws -> ReleaseNotes? {
        let data = try await Web.get("https://api.github.com/repos/\(repo)/releases?per_page=10")
        let text = releaseNotes(try JSONDecoder().decode([Notes].self, from: data), installed: installed, language: language, isOwn: repo == AppInventory.ownRepository)
        let link = URL(string: "https://github.com/\(repo)/releases")
        return ReleaseNotes.make(text, link: link) ?? ReleaseNotes(text: "", link: link)
    }

    static func releaseNotes(_ releases: [Notes], installed: String, language: Language, isOwn: Bool) -> String {
        guard let old = AppVersion(installed) else { return "" }
        let newer = releases.filter { !$0.prerelease && !$0.draft }.compactMap { release -> (String, String)? in
            let version = version(fromTag: release.tag_name)
            guard let new = AppVersion(version), new > old, var body = release.body else { return nil }
            // Die eigenen Texte stehen deutsch und englisch untereinander.
            if isOwn, case let halves = body.replacing("\r\n", with: "\n").components(separatedBy: "\n---\n"), halves.count == 2 {
                body = halves[language == .de ? 0 : 1]
            }
            let text = ReleaseNotes.plain(markdown: body).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : (version, text)
        }
        return newer.count == 1 ? newer[0].1 : newer.prefix(3).map { "\($0.0)\n\($0.1)" }.joined(separator: "\n\n")
    }
}
