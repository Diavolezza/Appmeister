import Foundation

/// Versionsangaben auf Seiten der Hersteller, für Apps ohne eigene Update-Adresse einzeln eingetragen
struct VendorSource {
    let url: String
    /// Die erste Klammer enthält die Version. Bei mehreren Treffern gilt die höchste.
    let pattern: String
    var confidence = Confidence.high
    var note: LocalText?
    var link: String?

    static let known: [String: VendorSource] = [
        "de.seccommerce.SecSignerMacOS": VendorSource(
            url: "https://seccommerce.com/download-secsigner-secsign-id/",
            pattern: #"SecSigner ([0-9.]+) für Mac ?OS ?X"#,
            link: "https://seccommerce.com/download-secsigner-secsign-id/"),
        "co.eclecticlight.SilentKnight": VendorSource(
            url: "https://raw.githubusercontent.com/hoakleyelc/updates/master/eclecticapps.plist",
            pattern: #"<string>SilentKnight2</string>\s*<key>Version</key>\s*<string>([0-9.]+)<"#,
            link: "https://eclecticlight.co/lockrattler-systhist/"),
        "co.eclecticlight.SilentKnight3": VendorSource(
            url: "https://raw.githubusercontent.com/hoakleyelc/updates/master/eclecticapps.plist",
            pattern: #"<string>SilentKnight3</string>\s*<key>Version</key>\s*<string>([0-9.]+)<"#,
            link: "https://eclecticlight.co/lockrattler-systhist/"),
        "Cisco-Systems.Spark": VendorSource(
            url: "https://help.webex.com/en-us/article/mqkve8",
            pattern: #"[Ss]low [Cc]hannel(?:(?!<h3)[\s\S]){0,1200}?>\s*Mac[^<0-9]{1,12}([0-9.]+)"#,
            confidence: .medium,
            note: LocalText("Stand im langsamen Kanal von Webex", "Current version in the Webex slow channel"),
            link: "https://help.webex.com/en-us/article/mqkve8"),
        "com.adobe.acc.AdobeCreativeCloud": VendorSource(
            url: "https://ffc-static-cdn.oobesaas.adobe.com/features/v3/macarm64/ccdConfig.xml",
            pattern: #"ccd\.fw\.update\.greenline\.latest[^{]{0,80}\{\s*"version":\s*"([0-9.]+)"#,
            link: "https://helpx.adobe.com/creative-cloud/release-note/cc-release-notes.html"),
        "Sonargraph": VendorSource(
            url: "https://eclipse.hello2morrow.com/doc/standalone/content/index.html",
            pattern: #"class="subtitle">Version ([0-9.]+)<"#,
            confidence: .medium,
            note: LocalText("Version des Handbuchs, der Download verlangt eine Anmeldung", "Version of the manual, the download requires a login"),
            link: "https://www.hello2morrow.com/products/sonargraph"),
        "com.bkl.HUE-Intuition": VendorSource(
            url: "https://huehd.com/de/unterstutzung/faq-2/",
            pattern: #"HUEIntuitionMAC\.zip"[^>]*>\s*HUE Intuition version ([0-9.]+)"#,
            link: "https://huehd.com/de/unterstutzung/faq-2/#faq-4240"),
        "org.python.IDLE": VendorSource(
            url: "https://endoflife.date/api/python/{major.minor}.json",
            pattern: #""latest":\s*"([0-9.]+)""#,
            note: LocalText("Gehört zu Python und wird mit dem Python-Installer aktualisiert", "Part of Python, updated with the Python installer"),
            link: "https://www.python.org/downloads/macos/"),
        "org.filezilla-project.filezilla": VendorSource(
            url: "https://repology.org/api/v1/project/filezilla",
            pattern: #""version":\s*"([0-9.]+)"[^{}]*"status":\s*"newest""#,
            confidence: .medium,
            note: LocalText("Angabe von Repology, einem Vergleich vieler Paketquellen", "Reported by Repology, a comparison of many package repositories"),
            link: "https://filezilla-project.org/download.php?type=client"),
    ]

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
