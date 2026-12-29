import Foundation

/// Merkt sich, seit wann der Homebrew-Katalog für eine installierte Version etwas Neueres meldet.
/// Bleibt die App lange zurück, liegt es nicht mehr an einer Verteilung in Etappen.
public struct Pending: Codable, Sendable, Equatable {
    public static let limit: TimeInterval = 7 * 24 * 3600

    public var versionKey: String
    public var since: Date

    public init(versionKey: String, since: Date) {
        self.versionKey = versionKey
        self.since = since
    }

    /// Neue Einträge beginnen mit `date`. Hat sich die installierte Version geändert, beginnt die Frist neu.
    /// Eine fehlgeschlagene Abfrage setzt sie nicht zurück.
    public static func update(_ old: [String: Pending], apps: [AppReport], date: Date) -> [String: Pending] {
        var result: [String: Pending] = [:]
        for report in apps {
            let known = old[report.id].flatMap { $0.versionKey == report.app.versionKey ? $0 : nil }
            if report.isCatalogOnly {
                result[report.id] = known ?? Pending(versionKey: report.app.versionKey, since: date)
            } else if report.status == .failed {
                result[report.id] = known
            }
        }
        return result
    }

    public static func isOverdue(_ report: AppReport, in pending: [String: Pending], date: Date) -> Bool {
        guard report.isCatalogOnly, let entry = pending[report.id], entry.versionKey == report.app.versionKey else { return false }
        return date.timeIntervalSince(entry.since) >= limit
    }
}
