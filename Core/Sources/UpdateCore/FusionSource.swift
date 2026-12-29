import Foundation

/// VMware Fusion: Der Download verlangt eine Anmeldung, die Versionshinweise von Broadcom sind öffentlich.
/// Dort heißt die Version 26H2, in der App 26.5.0. Vergleichbar ist nur die Build-Nummer.
enum FusionSource {
    static let bundleID = "com.vmware.fusion"
    private static let host = "https://techdocs.broadcom.com"
    private static let base = "/us/en/vmware-cis/desktop-hypervisors/fusion-pro/"

    struct Release: Equatable {
        let name: String
        let build: Int
    }

    static func check(_ app: InstalledApp) async -> Finding {
        do {
            guard let installed = app.build.flatMap({ Int($0) }) else { throw SourceError("Installierter Build unbekannt", "Installed build unknown") }
            // Jede Versionsseite verlinkt auch die neueren Versionen.
            guard let newest = newestVersion(in: try await page(base + "26H2.html")) else {
                throw SourceError("Keine Version auf der Seite von Broadcom gefunden", "No version found on the Broadcom page")
            }
            var releases: [Release] = []
            for link in releaseNotes(in: try await page(base + newest + "/release-notes.html")) {
                if let release = release(in: try await page(link)) { releases.append(release) }
            }
            guard let latest = releases.max(by: { $0.build < $1.build }) else {
                throw SourceError("Keine Build-Nummer in den Versionshinweisen gefunden", "No build number found in the release notes")
            }
            return Finding(source: .vendor, confidence: .high, latest: latest.name, isNewer: latest.build > installed,
                           note: LocalText("Verglichen über die Build-Nummer \(latest.build)", "Compared by build number \(latest.build)"), link: host + base + newest + "/release-notes.html")
        } catch {
            return Finding(source: .vendor, confidence: .low, error: SourceError.text(of: error))
        }
    }

    private static func page(_ path: String) async throws -> String {
        String(decoding: try await Web.get(host + path), as: UTF8.self)
    }

    static func newestVersion(in html: String) -> String? {
        html.matches(of: /fusion-pro\/([0-9]{2}H[0-9])/).map { String($0.1) }.max()
    }

    static func releaseNotes(in html: String) -> [String] {
        Set(html.matches(of: /href="(\/[^"]*\/release-notes\/vmware-fusion-[^"\/]*-release-notes\.html)"/).map { String($0.1) }).sorted()
    }

    static func release(in html: String) -> Release? {
        let text = html.replacing(/<[^>]*>/, with: " ").replacing("&nbsp;", with: " ")
        guard let match = text.firstMatch(of: /Fusion(?:\s+Pro)?\s+([0-9]{2}H[0-9](?:u[0-9]+)?)\s*\|[^|]{0,40}\|\s*Build\s+([0-9]+)/),
              let build = Int(match.2) else { return nil }
        return Release(name: String(match.1), build: build)
    }
}
