import Foundation

/// Meldung einer App, die nicht geprüft werden kann. Beide Wege öffnen nur einen Entwurf.
public struct Submission: Sendable {
    let name: String
    let bundleID: String
    let version: String
    let problem: LocalText?
    let appVersion: String
    let system: String

    public init(_ report: AppReport, appVersion: String, system: String) {
        name = report.app.name
        bundleID = report.app.bundleID
        version = [report.app.version, report.app.build.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")
        problem = report.findings.lazy.compactMap(\.error).first
        self.appVersion = appVersion
        self.system = system
    }

    /// Die Namen der Felder stehen in `.github/ISSUE_TEMPLATE/app.yml`.
    public var github: URL {
        url("https://github.com/Diavolezza/Appmeister/issues/new", [
            ("template", "app.yml"), ("title", "App: \(name)"), ("app", name), ("bundle", bundleID), ("version", version),
            ("problem", problem?.en ?? ""), ("system", "Appmeister \(appVersion), macOS \(system)"),
        ])
    }

    public func mail(_ language: Language) -> URL {
        let text = LocalText("Webseite mit der aktuellen Version (falls bekannt):", "Website showing the current version (if known):")
        var lines = [
            "App: \(name)",
            LocalText("Kennung: ", "Identifier: ")[language] + bundleID,
            LocalText("Installierte Version: ", "Installed version: ")[language] + version,
        ]
        if let problem { lines.append(LocalText("Fehler: ", "Error: ")[language] + problem[language]) }
        lines += ["Appmeister \(appVersion), macOS \(system)", "", text[language], ""]
        return url("mailto:dev@wanner-it.de", [("subject", "Appmeister: \(name)"), ("body", lines.joined(separator: "\r\n"))])
    }

    private func url(_ base: String, _ fields: [(String, String)]) -> URL {
        // Ein Pluszeichen käme sonst als Leerzeichen an, deshalb gilt nur dieser enge Zeichensatz.
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let query = fields.filter { !$0.1.isEmpty }
            .map { $0.0 + "=" + ($0.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "") }.joined(separator: "&")
        return URL(string: base + "?" + query)!
    }
}
