import Foundation

/// Merkt sich jede Aktualisierung, die beim Vergleich zweier Ergebnisse auffällt.
/// Ob das Update hier, im App Store oder in der App selbst lief, ist dabei gleich.
public struct UpdateHistory: Codable, Sendable, Equatable {
    public struct Entry: Codable, Sendable, Equatable {
        public var date: Date
        public var name: String
        public var isBrew: Bool
        public var from: String
        public var to: String
    }

    public struct Count: Sendable, Equatable {
        public var apps = 0
        public var brew = 0
        public var total: Int { apps + brew }
    }

    public var since: Date
    public private(set) var entries: [Entry] = []

    public init(since: Date) { self.since = since }

    /// Casks mit einer App im Programme-Ordner zählen als App, alle übrigen Pakete unter Homebrew.
    /// Neu installierte Einträge zählen nicht, Systemapps auch nicht, weil sie mit macOS kommen.
    public mutating func record(from old: ScanResult, to new: ScanResult, date: Date = .now) {
        let before = Dictionary(old.apps.map { ($0.id, $0.app) }, uniquingKeysWith: { first, _ in first })
        for app in new.apps.map(\.app) where !app.isSystem {
            guard let was = before[app.path], Self.isUpdate(from: was, to: app) else { continue }
            entries.append(Entry(date: date, name: app.name, isBrew: false, from: was.version ?? "", to: app.version ?? ""))
        }

        let tokens = Set((old.apps + new.apps).compactMap(\.app.caskToken))
        let packages = Dictionary((old.brewInstalled ?? []).map { (Self.key($0), $0) }, uniquingKeysWith: { first, _ in first })
        for item in new.brewInstalled ?? [] where !(item.isCask && tokens.contains(item.token)) {
            guard let was = packages[Self.key(item)], was.installed != item.installed, !Self.isOlder(item.installed, than: was.installed) else { continue }
            entries.append(Entry(date: date, name: item.token, isBrew: true, from: was.installed, to: item.installed))
        }
    }

    /// `brew outdated` stellt dem Namen manchmal den Tap voran, `brew list` nicht.
    private static func key(_ item: BrewItem) -> String { (item.isCask ? "cask/" : "formula/") + item.token }

    private static func isUpdate(from old: InstalledApp, to new: InstalledApp) -> Bool {
        guard old.bundleID == new.bundleID, old.versionKey != new.versionKey else { return false }
        if old.version != new.version { return !isOlder(new.version ?? "", than: old.version ?? "") }
        return !isOlder(new.build ?? "", than: old.build ?? "")
    }

    private static func isOlder(_ a: String, than b: String) -> Bool {
        guard let a = AppVersion(a), let b = AppVersion(b) else { return false }
        return a < b
    }

    // MARK: Auswertung

    public var total: Count { count { _ in true } }

    /// Aktualisierungen im selben Kalenderabschnitt wie `date`
    public func count(_ unit: Calendar.Component, of date: Date = .now, calendar: Calendar = .current) -> Count {
        guard let interval = calendar.dateInterval(of: unit, for: date) else { return Count() }
        return count { $0.date >= interval.start && $0.date < interval.end }
    }

    /// Die letzten Abschnitte bis `date`, der älteste zuerst, auch solche ohne Aktualisierung
    public func series(_ unit: Calendar.Component, last number: Int, until date: Date = .now,
                       calendar: Calendar = .current) -> [(start: Date, count: Count)] {
        guard let current = calendar.dateInterval(of: unit, for: date)?.start else { return [] }
        return (0..<number).reversed().compactMap { offset in
            calendar.date(byAdding: unit, value: -offset, to: current).map { ($0, count(unit, of: $0, calendar: calendar)) }
        }
    }

    private func count(where matches: (Entry) -> Bool) -> Count {
        entries.reduce(into: Count()) { sum, entry in
            guard matches(entry) else { return }
            if entry.isBrew { sum.brew += 1 } else { sum.apps += 1 }
        }
    }
}
