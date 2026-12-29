import Foundation

/// Versionsnummer als Zahlenfolge. Präfixe wie "v" und Anhänge wie "-beta" oder "t" werden abgeschnitten.
public struct AppVersion: Comparable, Sendable {
    public let components: [Int]

    public init?(_ text: String) {
        guard let match = text.firstMatch(of: /\d+(?:\.\d+)*/) else { return nil }
        let parts = match.output.split(separator: ".").compactMap { Int($0) }
        guard !parts.isEmpty else { return nil }
        components = parts
    }

    public static func < (a: AppVersion, b: AppVersion) -> Bool { a.order(b) < 0 }
    public static func == (a: AppVersion, b: AppVersion) -> Bool { a.order(b) == 0 }

    private func order(_ other: AppVersion) -> Int {
        for i in 0..<max(components.count, other.components.count) {
            let l = i < components.count ? components[i] : 0
            let r = i < other.components.count ? other.components[i] : 0
            if l != r { return l < r ? -1 : 1 }
        }
        return 0
    }
}

public enum VersionCheck {
    /// Vergleicht eine installierte App mit einer Versionsangabe aus dem Cask-Katalog ("4.103.0,249122").
    /// nil: nicht vergleichbar. true: der Katalog hat eine neuere Version.
    public static func caskIsNewer(cask: String, version: String?, build: String?) -> Bool? {
        let parts = cask.split(separator: ",").map(String.init)
        guard let first = parts.first, let latest = AppVersion(first) else { return nil }
        let short = version.flatMap { AppVersion($0) }
        let buildVersion = build.flatMap { AppVersion($0) }

        // Manche Casks enthalten die Buildnummer hinter dem Komma, andere setzen sie mit Punkt fort.
        let joined = AppVersion(parts.joined(separator: "."))
        if let joined, joined == short || joined == buildVersion { return false }

        // Die Buildnummer ist nur vergleichbar, wenn sie nach demselben Schema aufgebaut ist.
        if let buildVersion, buildVersion.components.count > 1,
           buildVersion.components[0] == latest.components[0], buildVersion >= latest { return false }

        guard let installed = short ?? buildVersion else { return nil }
        return latest > installed
    }
}
