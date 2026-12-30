import Foundation

/// Versionsangabe auf einer Seite des Herstellers, für Apps ohne eigene Update-Adresse
struct VendorSource: Sendable {
    let url: String
    /// Die erste Klammer enthält die Version. Bei mehreren Treffern gilt die höchste.
    let pattern: String
    var confidence = Confidence.high
    var note: LocalText?
    var link: String?

    func check(_ app: InstalledApp) async -> Finding {
        do {
            guard let old = app.version.flatMap({ AppVersion($0) }) else { throw SourceError("Installierte Version unbekannt", "Installed version unknown") }
            let minor = old.components.prefix(2).map(String.init).joined(separator: ".")
            let text = String(decoding: try await Web.get(url.replacing("{major.minor}", with: minor)), as: UTF8.self)
            guard let latest = try version(in: text), let new = AppVersion(latest) else {
                throw SourceError("Keine Version auf der Seite des Herstellers gefunden", "No version found on the vendor page")
            }
            return Finding(source: .vendor, confidence: confidence, latest: latest, isNewer: new > old, note: note, link: link)
        } catch {
            return Finding(source: .vendor, confidence: .low, error: SourceError.text(of: error))
        }
    }

    func version(in text: String) throws -> String? {
        try text.matches(of: Regex(pattern, as: (Substring, Substring).self)).map { String($0.output.1) }
            .compactMap { text in AppVersion(text).map { (text, $0) } }
            .max { $0.1 < $1.1 }?.0
    }
}
