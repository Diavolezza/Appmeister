import Foundation

struct AppStoreSource {
    let country: String
    /// Kennungen aller installierten Apps, um einen schon installierten Nachfolger zu erkennen
    var installedIDs: Set<String> = []

    /// Apps, die Apple unter neuer Kennung neu veröffentlicht hat. Die alte Kennung liefert keine Treffer mehr.
    static let successors = [
        "com.apple.iWork.Keynote": "com.apple.Keynote",
        "com.apple.iWork.Numbers": "com.apple.Numbers",
        "com.apple.iWork.Pages": "com.apple.Pages",
    ]

    struct Entry: Decodable {
        let trackId: Int
        let version: String
        let kind: String?
        let minimumOsVersion: String?
    }
    private struct Response: Decodable { let results: [Entry] }

    func check(_ app: InstalledApp) async -> Finding {
        do {
            if let itemID = app.iosItemID {
                guard let entry = try await lookup("id=\(itemID)") else { throw SourceError("Nicht mehr im App Store", "No longer in the App Store") }
                return finding(app, entry: entry, latest: entry.version)
            }
            if let entry = try await lookup("bundleId=\(Self.escaped(app.bundleID))&entity=macSoftware") {
                // Bei Apps für iPhone und Mac liefert die Abfrage den Stand fürs iPhone. Die Store-Seite hat den für den Mac.
                let page = try? await macVersionFromPage(entry.trackId)
                if entry.kind != "mac-software", page == nil {
                    var result = finding(app, entry: entry, latest: entry.version)
                    result.confidence = .low
                    result.note = LocalText("Version gilt fürs iPhone, der Stand für den Mac war nicht abrufbar", "This version is for iPhone, the Mac version could not be retrieved")
                    return result
                }
                let latest = entry.kind == "mac-software" ? Self.newest(entry.version, page) : page!
                return finding(app, entry: entry, latest: latest)
            }
            if let newID = Self.successors[app.bundleID], let entry = try await lookup("bundleId=\(newID)&entity=macSoftware") {
                let page = try? await macVersionFromPage(entry.trackId)
                var result = finding(app, entry: entry, latest: page ?? entry.version)
                (result.isNewer, result.note) = Self.successorState(newID, installedIDs: installedIDs)
                return result
            }
            throw SourceError("Nicht mehr im App Store", "No longer in the App Store")
        } catch {
            return Finding(source: .appStore, confidence: .low, error: SourceError.text(of: error))
        }
    }

    static func successorState(_ newID: String, installedIDs: Set<String>) -> (isNewer: Bool, note: LocalText) {
        installedIDs.contains(newID)
            ? (false, LocalText("Die neue App ist schon installiert. Diese alte Version bekommt keine Updates mehr.", "The new app is already installed. This old version no longer receives updates."))
            : (true, LocalText("Im App Store als neue App. Die installierte Version bekommt keine Updates mehr.", "Available in the App Store as a new app. The installed version no longer receives updates."))
    }

    private func finding(_ app: InstalledApp, entry: Entry, latest: String) -> Finding {
        var result = Finding(source: .appStore, confidence: .high, latest: latest,
                             link: "macappstore://apps.apple.com/app/id\(entry.trackId)")
        if let new = AppVersion(latest), let old = app.version.flatMap({ AppVersion($0) }) { result.isNewer = new > old }
        if entry.kind == "mac-software", let minimum = entry.minimumOsVersion, !SystemVersion.satisfies(minimum) {
            result.isNewer = false
            result.note = LocalText("Version \(latest) braucht macOS \(minimum)", "Version \(latest) requires macOS \(minimum)")
        }
        return result
    }

    /// Kennungen stammen aus fremden Apps und können Zeichen enthalten, die in einer Adresse eine Bedeutung haben.
    static func escaped(_ id: String) -> String {
        id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.intersection(.init(charactersIn: "\0"..."\u{7F}")).union(.init(charactersIn: "-._"))) ?? id
    }

    private func lookup(_ query: String) async throws -> Entry? {
        for region in country == "us" ? ["us"] : [country, "us"] {
            let data = try await Web.get("https://itunes.apple.com/lookup?\(query)&country=\(region)")
            if let entry = try JSONDecoder().decode(Response.self, from: data).results.first { return entry }
        }
        return nil
    }

    private func macVersionFromPage(_ id: Int) async throws -> String {
        let data = try await Web.get("https://apps.apple.com/\(country)/app/id\(id)?platform=mac")
        guard let version = Self.version(inPage: String(decoding: data, as: UTF8.self)) else {
            throw SourceError("Keine Version auf der Store-Seite", "No version on the store page")
        }
        return version
    }

    static func version(inPage html: String) -> String? {
        html.firstMatch(of: /"primarySubtitle":"Version ([0-9][^"]*)"/).map { String($0.1) }
    }

    static func newest(_ a: String, _ b: String?) -> String {
        guard let b, let right = AppVersion(b), let left = AppVersion(a) else { return a }
        return right > left ? b : a
    }
}

enum SystemVersion {
    static func satisfies(_ minimum: String) -> Bool {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        guard let needed = AppVersion(minimum),
              let current = AppVersion("\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)") else { return true }
        return needed <= current
    }
}
