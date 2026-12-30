import Foundation
import Testing
@testable import UpdateCore

private func app(_ version: String?, _ build: String? = nil, name: String = "Test", id: String = "de.test.app") -> InstalledApp {
    InstalledApp(path: "/Applications/\(name).app", name: name, bundleID: id, version: version, build: build)
}

private func vendor(_ id: String) -> VendorSource? {
    guard case .vendor(let source) = SourceList.bundled.apps[id] else { return nil }
    return source
}

@Test func versionsCompareNumerically() {
    #expect(AppVersion("1.10")! > AppVersion("1.9")!)
    #expect(AppVersion("1.2")! == AppVersion("1.2.0")!)
    #expect(AppVersion("XQuartz-2.8.8")! == AppVersion("v2.8.8")!)
    #expect(AppVersion("ohne Zahl") == nil)
}

@Test(arguments: [
    ("4.103.0,249122", "4.103.0", "249122", false),          // Docker
    ("4.52.0,11", "4.52.0.11", "4.52.0.11", false),          // ClickShare
    ("16.118.26121439", "16.118.1", "16.118.26121929", false), // Outlook: installiert ist neuer
    ("7.3.0.93366", "7.3.0 (93366)", "7.3.0.93366", false),  // Zoom
    ("5.31.1.4442", "5.31.1", "5.31.1.4442", false),         // Malwarebytes
    ("1.13.3", "1.13.5", "1.13.5", false),                   // Freeplane: Katalog hinkt hinterher
    ("4.0.1-53be01da", "4.0.1", "4.0.1", false),             // GitHub Desktop
    ("7.50.3", "7.30", "2282", true),                        // iStat Menus
    ("5.0,2", "4.103.0", "249122", true),
])
func caskVersions(cask: String, version: String, build: String, newer: Bool) {
    #expect(VersionCheck.caskIsNewer(cask: cask, version: version, build: build) == newer)
}

private let appcast = """
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
<item><sparkle:version>7470</sparkle:version><sparkle:shortVersionString>12.6</sparkle:shortVersionString><sparkle:channel>beta</sparkle:channel></item>
<item><sparkle:version>9999</sparkle:version><sparkle:shortVersionString>13</sparkle:shortVersionString><sparkle:minimumSystemVersion>99.0</sparkle:minimumSystemVersion></item>
<item><enclosure url="x" sparkle:version="7351" sparkle:shortVersionString="12.5.4"/></item>
<item><enclosure url="x" sparkle:version="7341" sparkle:shortVersionString="12.5.3"/></item>
</channel></rss>
"""

@Test func sparkleSkipsBetaAndNewerSystems() throws {
    let items = AppcastParser.parse(Data(appcast.utf8))
    #expect(items.count == 4)
    let current = try #require(SparkleSource.evaluate(items, app: app("12.5.4", "7351")))
    #expect(!current.isNewer)
    let old = try #require(SparkleSource.evaluate(items, app: app("12.5.3", "7341")))
    #expect(old.isNewer && old.latest == "12.5.4")
}

@Test func readsMacVersionFromStorePage() {
    #expect(AppStoreSource.version(inPage: #"{"primarySubtitle":"Version 4.4.0","secondarySubtitle":"x"}"#) == "4.4.0")
}

@Test func githubTags() {
    #expect(GitHubSource.version(fromTag: "5_12_1") == "5.12.1")
    #expect(GitHubSource.version(fromTag: "v0.33.1") == "0.33.1")
}

@Test func electronYAML() {
    let yaml = SimpleYAML.topLevel("version: 8.39.3\nfiles:\n  - url: a.zip\n    version: 1\nprovider: 'generic'\n")
    #expect(yaml == ["version": "8.39.3", "provider": "generic"])
}

private let casks = """
[{"token":"bookends","name":["Bookends"],"version":"15","artifacts":[{"zap":[{"trash":["~/Library/x/com.microsoft.Word"]}]}]},
 {"token":"microsoft-word","name":["Microsoft Word"],"version":"16.2","artifacts":[{"zap":[{"trash":["~/Library/Preferences/com.microsoft.Word.plist"]}]}]},
 {"token":"eclipse-java","name":["Eclipse"],"version":"4.42","artifacts":[{"uninstall":[{"quit":"epp.package.java"}]},{"app":["Eclipse.app",{"target":"Eclipse Java.app"}]}]},
 {"token":"eclipse-jee","name":["Eclipse"],"version":"4.42","artifacts":[{"uninstall":[{"quit":"epp.package.jee"}]},{"app":["Eclipse.app"]}]},
 {"token":"fremd","name":["Fremd"],"version":"2","artifacts":[{"uninstall":[{"quit":"com.other"}]},{"app":["Pencil.app"]}]},
 {"token":"istat-menus","name":["iStats Menus"],"version":"7.50.3","artifacts":[{"app":["iStat Menus.app"]}]},
 {"token":"silentknight","name":["SilentKnight"],"version":"3.02","artifacts":[{"app":["sk302/SilentKnight3.app"]},{"zap":[{"trash":["~/x/co.eclecticlight.SilentKnight"]}]}]}]
"""

@Test func catalogMatching() throws {
    let catalog = try CaskCatalog(json: Data(casks.utf8))
    #expect(catalog.match(app("16.1", name: "Microsoft Word", id: "com.microsoft.Word"))?.entry.token == "microsoft-word")
    #expect(catalog.match(app("4.42", name: "Eclipse", id: "epp.package.jee"))?.entry.token == "eclipse-jee")
    #expect(catalog.match(app("1", name: "Pencil", id: "vn.pencil"))?.confidence == .low)
    #expect(catalog.match(app("2.14", name: "SilentKnight", id: "co.eclecticlight.SilentKnight")) == nil)
    #expect(catalog.match(app("1", name: "Unbekannt", id: "de.unbekannt")) == nil)
}

@Test func brewOutput() throws {
    let text = #"==> Meldung"# + "\n" + #"{"formulae":[{"name":"jq","installed_versions":["1.7"],"current_version":"1.8","pinned":false}],"casks":[{"name":"hex","installed_versions":["3.9.0"],"current_version":"3.9.1"}]}"#
    let items = try Homebrew.parse(Data(text.utf8))
    #expect(items.map(\.id) == ["formula/jq", "cask/hex"])
    // Die App hat sich selbst aktualisiert, nur der Eintrag bei Homebrew ist alt.
    #expect(!Scanner.homebrew(app("3.9.1"), token: "hex", outdated: .success(items)).isNewer)
    #expect(Scanner.homebrew(app("3.9.0"), token: "hex", outdated: .success(items)).isNewer)
}

@Test func statusRules() {
    let failed = Finding(source: .sparkle, confidence: .low, error: "x")
    let newer = Finding(source: .caskCatalog, confidence: .medium, latest: "2", isNewer: true)
    let store = Finding(source: .appStore, confidence: .high, latest: "1")
    #expect(AppReport(app: app("1"), findings: []).status == .uncheckable)
    #expect(AppReport(app: app("1"), findings: [failed]).status == .failed)
    #expect(AppReport(app: app("1"), findings: [failed, newer]).status == .possible)
    #expect(AppReport(app: app("1"), findings: [newer, Finding(source: .vendor, confidence: .high, latest: "2", isNewer: true)]).status == .update)
    #expect(AppReport(app: app("1"), findings: [newer, store]).status == .current)
}

@Test func installedSuccessorIsNoUpdate() {
    #expect(AppStoreSource.successorState("com.apple.Pages", installedIDs: ["com.apple.iWork.Pages"]).isNewer)
    #expect(!AppStoreSource.successorState("com.apple.Pages", installedIDs: ["com.apple.iWork.Pages", "com.apple.Pages"]).isNewer)
}

@Test func vendorPatterns() throws {
    let secSigner = try #require(vendor("de.seccommerce.SecSignerMacOS"))
    #expect(try secSigner.version(in: "<h3>SecSigner 8.4 für Mac OS X</h3>") == "8.4")
    let silentKnight = try #require(vendor("co.eclecticlight.SilentKnight"))
    let plist = "<string>SilentKnight2</string>\n<key>Version</key>\n<string>2.14</string> <string>SilentKnight3</string>\n<key>Version</key>\n<string>3.02</string>"
    #expect(try silentKnight.version(in: plist) == "2.14")
}

@Test func successorIsHintNotUpdate() throws {
    let catalog = try CaskCatalog(json: Data(casks.utf8))
    let old = app("2.14", name: "SilentKnight", id: "co.eclecticlight.SilentKnight")
    let hint = try #require(catalog.successor(of: old, installedFiles: ["silentknight.app"]))
    let current = Finding(source: .vendor, confidence: .high, latest: "2.14")
    let report = AppReport(app: old, findings: [current, hint])
    #expect(report.status == .possible && report.headline?.latest == "3.02")
    #expect(catalog.successor(of: old, installedFiles: ["silentknight.app", "silentknight3.app"]) == nil)
}

@Test func exclusionEndsWithNewInstalledVersion() {
    let old = app("7.30", "2282")
    let scanner = Scanner(country: "de", excluded: [old.path: old.versionKey])
    #expect(scanner.isExcluded(old))
    #expect(!scanner.isExcluded(app("7.50", "2300")))
    #expect(!scanner.isExcluded(app("7.30", "2282", name: "Andere")))
}

@Test func webexUsesUpgradeFromUserFolder() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try "46.10.0.36157\n".write(to: file, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: file) }
    var webex = app("46.6.0.35178", "35178")
    AppInventory.use(AppInventory.webexVersion(file: file.path), in: &webex)
    #expect(webex.version == "46.10.0.36157")
    var newer = app("46.12.0.36362", "36362")
    AppInventory.use(AppInventory.webexVersion(file: file.path), in: &newer)
    #expect(newer.version == "46.12.0.36362")
}

@Test func webexSlowChannel() throws {
    let source = try #require(vendor("Cisco-Systems.Spark"))
    let html = "<h3>Dez</h3><p>today's releases</p><p>Mac—46.12.0.36362</p><h3>Nov</h3><p>VDI to the Slow Channel</p><p>VDI—46.10.0.36183</p><h3>Nov</h3><p>x</p><p>Mac—46.11.0.36194</p><h3>Okt</h3><p>46.10 Slow Channel</p><p>Mac—46.10.0.36157</p>"
    #expect(try source.version(in: html) == "46.10.0.36157")
}

@Test func adobeConfig() throws {
    let source = try #require(vendor("com.adobe.acc.AdobeCreativeCloud"))
    let xml = #"<feature-entry id="ccd.fw.update.greenline.5.2" state="ENABLED"><data>{ "version": "9.2.1.441" }</data></feature-entry><feature-entry id="ccd.fw.update.greenline.latest" state="ENABLED"><data>{ "version": "6.11.1.1.9", "rules": {} }</data></feature-entry>"#
    #expect(try source.version(in: xml) == "6.11.1.1.9")
    #expect(AdobeVersion.creativeCloud(database: "/gibt/es/nicht.db") == nil)
}

@Test func discordUsesNewestCopy() {
    let base = "/Users/x/Library/Application Support/discord/"
    #expect(AppInventory.discordVersion(paths: ["/Applications/Discord.app", base + "phoenix-2.0.102170/Discord.app",
                                                base + "app-0.0.99/Discord.app", base + "app-0.0.429/launcher/Discord.app"]) == "0.0.429")
    #expect(AppInventory.discordVersion(paths: ["/Applications/Discord.app"]) == nil)
}

@Test func iStatMenusIgnoresThirdDigit() throws {
    let catalog = try CaskCatalog(json: Data(casks.utf8))
    #expect(catalog.check(app("7.50", "2395", name: "iStat Menus", id: "com.bjango.istatmenus"))?.isNewer == false)
    #expect(catalog.check(app("7.30", "2282", name: "iStat Menus", id: "com.bjango.istatmenus"))?.isNewer == true)
}

@Test func fusionReleaseNotes() {
    let base = "/us/en/vmware-cis/desktop-hypervisors/fusion-pro/"
    #expect(FusionSource.newestVersion(in: "\(base)25H2.html \(base)27H1.html \(base)26H2.html") == "27H1")
    let notes = base + "26H1/release-notes/vmware-fusion-26h1u1-release-notes.html"
    #expect(FusionSource.releaseNotes(in: "<a href=\"\(notes)\">x</a><a href=\"\(notes)\">y</a><a href=\"\(base)26H1.html\">z</a>") == [notes])
    #expect(FusionSource.release(in: "<b>VMware Fusion Pro 26H1u1</b> | 03 SEP 2026 | <b>Build 25689522</b>") == .init(name: "26H1u1", build: 25689522))
}

@Test func hueIntuitionUsesCurrentMacVersion() throws {
    let source = try #require(vendor("com.bkl.HUE-Intuition"))
    let html = #"<a href="x/HUEIntuitionWIN.zip">HUE Intuition version 3.0.0.0 (Windows)</a><a href="x/HUEIntuitionMAC.zip">HUE Intuition version 2.0.0.4 (macOS)</a><a href="x/HUEIntuitionMAC-QT.zip">HUE Intuition version 9.7.1.9 (alt)</a>"#
    #expect(try source.version(in: html) == "2.0.0.4")
}

@Test func brewInstalledPackages() {
    let list = Homebrew.parseList(Data("jq 1.6 1.7\nxz 5.8\n".utf8), isCask: false)
        + Homebrew.parseList(Data("hex 3.9.0\n".utf8), isCask: true)
    #expect(list.map(\.installed) == ["1.7", "5.8", "3.9.0"])
    let outdated = [BrewItem(name: "anomalyco/tap/hex", installed: "3.9.0", latest: "3.9.1", isCask: true, pinned: false)]
    let merged = Homebrew.merge(list, outdated: outdated)
    #expect(merged.count == 3)
    #expect(merged.filter(\.isOutdated).map(\.latest) == ["3.9.1"])
}

@Test func overdueAfterSevenDays() {
    let newer = Finding(source: .caskCatalog, confidence: .medium, latest: "2", isNewer: true)
    let start = Date(timeIntervalSince1970: 0), day: TimeInterval = 86400
    let old = AppReport(app: app("1"), findings: [newer])
    var pending = Pending.update([:], apps: [old], date: start)
    pending = Pending.update(pending, apps: [old], date: start + 3 * day)
    // Ein Fehler zwischendurch setzt die Frist nicht zurück.
    pending = Pending.update(pending, apps: [AppReport(app: app("1"), findings: [Finding(source: .sparkle, confidence: .low, error: "x")])], date: start + 4 * day)
    #expect(!Pending.isOverdue(old, in: pending, date: start + 6 * day))
    #expect(Pending.isOverdue(old, in: pending, date: start + 7 * day))
    // Nach einem Update beginnt die Frist neu.
    let updated = AppReport(app: app("1.5"), findings: [newer])
    #expect(!Pending.isOverdue(updated, in: pending, date: start + 7 * day))
    #expect(Pending.update(pending, apps: [updated], date: start + 7 * day).values.first?.since == start + 7 * day)
    // Hinweise auf Nachfolge-Apps zählen nie als Update.
    var successor = newer
    successor.isSuccessor = true
    #expect(Pending.update([:], apps: [AppReport(app: app("1"), findings: [successor])], date: start).isEmpty)
}

@Test func incompleteScan() {
    let good = AppReport(app: app("1"), findings: [Finding(source: .sparkle, confidence: .high, latest: "1")])
    let bad = AppReport(app: app("1"), findings: [Finding(source: .sparkle, confidence: .low, error: "x")])
    #expect(ScanResult.isIncomplete([good, bad, bad], catalogLoaded: true))
    #expect(ScanResult.isIncomplete([good, good], catalogLoaded: false))
    #expect(!ScanResult.isIncomplete([good, good, bad], catalogLoaded: true))
}

@Test func localTextReadsOldResults() throws {
    let decoder = JSONDecoder()
    #expect(try decoder.decode([LocalText].self, from: Data(#"["Alt", {"de": "Ja", "en": "Yes"}]"#.utf8)) == [LocalText("Alt", "Alt"), LocalText("Ja", "Yes")])
    #expect(LocalText("Ja", "Yes")[.en] == "Yes")
}

private func fakeBrew(_ body: String) throws -> String {
    let url = FileManager.default.temporaryDirectory.appending(path: "brew-\(UUID().uuidString)")
    try "#!/bin/sh\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return url.path
}

@Test func brewUpgradeCallsNamedPackage() async throws {
    let calls = FileManager.default.temporaryDirectory.appending(path: "calls-\(UUID().uuidString)")
    let brew = try fakeBrew("echo \"$@\" >> '\(calls.path)'")
    for isCask in [true, false] {
        try await Homebrew.upgrade(BrewItem(name: "jq", installed: "1", latest: "2", isCask: isCask, pinned: false), brew: brew)
    }
    #expect(try String(contentsOf: calls, encoding: .utf8) == "upgrade --cask jq\nupgrade --formula jq\n")
}

@Test func brewUpgradeReportsFailure() async throws {
    let item = BrewItem(name: "jq", installed: "1", latest: "2", isCask: false, pinned: false)
    let brew = try fakeBrew("echo 'Error: kaputt' >&2; exit 1")
    await #expect { try await Homebrew.upgrade(item, brew: brew) } throws: { ($0 as? SourceError)?.text.de == "kaputt" }
    #expect(Homebrew.failure(log: "sudo: a terminal is required to read the password")?.text.de.contains("App-Verwaltung") == true)
    #expect(Homebrew.failure(log: "sudo: a password is required\nError: `/usr/bin/sudo -E -- /usr/sbin/installer -pkg x`")?.text.de.contains("Mac-Passwort") == true)
    #expect(Homebrew.failure(log: "alles gut") == nil)
}

@Test func changedFindsUpdatedApp() throws {
    let app = FileManager.default.temporaryDirectory.appending(path: "Test-\(UUID().uuidString).app")
    try FileManager.default.createDirectory(at: app.appending(path: "Contents"), withIntermediateDirectories: true)
    let info = ["CFBundleIdentifier": "test.app", "CFBundleShortVersionString": "2.0", "CFBundleVersion": "2"]
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appending(path: "Contents/Info.plist"))
    var old = InstalledApp(path: app.path, name: "Test", bundleID: "test.app", version: "1.0", build: "1")
    old.caskToken = "test"
    let changed = Scanner.changed([AppReport(app: old, findings: [])])
    #expect(changed.first?.version == "2.0")
    #expect(changed.first?.caskToken == "test")
    #expect(Scanner.changed([AppReport(app: changed[0], findings: [])]).isEmpty)
}

private func package(_ name: String, _ version: String, latest: String? = nil, cask: Bool = false) -> BrewItem {
    BrewItem(name: name, installed: version, latest: latest ?? version, isCask: cask, pinned: false)
}

private func scan(_ apps: [InstalledApp], _ brew: [BrewItem]? = []) -> ScanResult {
    ScanResult(date: .now, apps: apps.map { AppReport(app: $0, findings: []) }, brew: [], brewInstalled: brew, warnings: [])
}

@Test func historyCountsOnlyUpdates() {
    var system = app("26.0", name: "Safari"), newSystem = app("27.0", name: "Safari")
    system.isSystem = true
    newSystem.isSystem = true
    var cask = app("1.0", name: "Cask"), newCask = app("1.1", name: "Cask")
    cask.caskToken = "cask"
    newCask.caskToken = "cask"
    let old = scan([app("1.0", name: "A"), app("2.0", "10", name: "Build"), app("3.0", name: "Zurück"), app("1.0", name: "Weg"), system, cask],
                   [package("wget", "1.0", latest: "1.1"), package("tap/x/eigen", "1.0", latest: "2.0"), package("jq", "1.7"), package("cask", "1.0", cask: true), package("font", "1.0", cask: true)])
    let new = scan([app("1.1", name: "A"), app("2.0", "11", name: "Build"), app("2.9", name: "Zurück"), app("1.0", name: "Neu"), newSystem, newCask],
                   [package("wget", "1.0_1"), package("eigen", "2.0"), package("jq", "1.7"), package("cask", "1.1", cask: true), package("font", "2.0", cask: true), package("neu", "1.0")])
    var history = UpdateHistory(since: .now)
    history.record(from: old, to: new)
    #expect(history.entries.filter { !$0.isBrew }.map(\.name) == ["A", "Build", "Cask"])
    #expect(history.entries.filter(\.isBrew).map(\.name) == ["wget", "eigen", "font"])
    history.record(from: new, to: new)
    #expect(history.total == .init(apps: 3, brew: 3))
    history.record(from: new, to: scan([], nil))   // Homebrew nicht abfragbar
    #expect(history.total.total == 6)
}

@Test func historyByPeriod() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
    calendar.locale = Locale(identifier: "de_DE")
    func day(_ y: Int, _ m: Int, _ d: Int) throws -> Date { try #require(calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))) }
    var history = UpdateHistory(since: try day(2025, 12, 1))
    for (index, date) in try [day(2025, 12, 1), day(2026, 11, 30), day(2026, 12, 27), day(2026, 12, 28), day(2026, 12, 30)].enumerated() {
        history.record(from: scan([app("\(index)")]), to: scan([app("\(index + 1)")]), date: date)
    }
    let today = try day(2026, 12, 30)   // Mittwoch, die Woche beginnt am 28.
    #expect(history.count(.weekOfYear, of: today, calendar: calendar).apps == 2)
    #expect(history.count(.month, of: today, calendar: calendar).apps == 3)
    #expect(history.count(.year, of: today, calendar: calendar).apps == 4)
    #expect(history.total.apps == 5)
    #expect(history.series(.month, last: 3, until: today, calendar: calendar).map(\.count.apps) == [0, 1, 3])
    #expect(history.series(.weekOfYear, last: 2, until: today, calendar: calendar).map(\.count.apps) == [1, 2])
    let copy = try JSONDecoder().decode(UpdateHistory.self, from: JSONEncoder().encode(history))
    #expect(copy == history)
}

@Test func bundledSourcesAreValid() throws {
    let url = try #require(SourceList.file)
    let raw = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: [String: Any]])
    // Fehlerhafte Einträge werden beim Laden übergangen, in der eigenen Liste darf es keine geben.
    #expect(SourceList.bundled.apps.count == raw["apps"]?.count)
    #expect(SourceList.bundled.apps.count >= 11)
}

@Test func sourceListSkipsBrokenEntries() throws {
    let list = try SourceList(json: Data(#"""
    {"apps": {
      "gut": {"name": "A", "url": "https://a.de", "pattern": "v([0-9.]+)", "neu": 1},
      "feed": {"feed": "https://a.de/appcast.xml"},
      "repo": {"github": "a/b"},
      "http": {"url": "http://a.de", "pattern": "v([0-9.]+)"},
      "file": {"feed": "file:///etc/passwd"},
      "muster": {"url": "https://a.de", "pattern": "v([0-9.+"},
      "klammer": {"url": "https://a.de", "pattern": "v[0-9.]+"},
      "pfad": {"github": "a/b/../c"},
      "leer": {"name": "X"},
      "typ": 5
    }}
    """#.utf8))
    #expect(Set(list.apps.keys) == ["gut", "feed", "repo"])
    #expect(throws: (any Error).self) { try SourceList(json: Data("404".utf8)) }
}

@Test func submissionLinks() throws {
    var installed = app("1.2+3", "45", name: "Foo & Bär", id: "de.foo.bar")
    installed.feedURL = "https://geheim.example/?key=1"
    let submission = Submission(AppReport(app: installed, findings: []), appVersion: "0.3.0", system: "27.3.1")
    let github = try #require(URLComponents(url: submission.github, resolvingAgainstBaseURL: false))
    #expect(github.host == "github.com" && github.path == "/Diavolezza/Appmeister/issues/new")
    #expect(github.queryItems?.first { $0.name == "app" }?.value == "Foo & Bär")
    #expect(github.percentEncodedQuery?.contains("+") == false)
    let mail = submission.mail(.de).absoluteString
    #expect(mail.hasPrefix("mailto:dev@wanner-it.de?subject="))
    #expect(mail.contains("de.foo.bar") && mail.contains("1.2%2B3") && !mail.contains("geheim"))
    let bug = Submission.bugOnGitHub(appVersion: "0.4.0", system: "27.3.1 (Build 26C91)").absoluteString
    #expect(bug == "https://github.com/Diavolezza/Appmeister/issues/new?template=bug.yml&system=Appmeister%200.4.0%2C%20macOS%2027.3.1%20%28Build%2026C91%29")
    #expect(Submission.bugByMail(.en, appVersion: "0.4.0", system: "27").absoluteString.hasPrefix("mailto:dev@wanner-it.de?subject=Appmeister%3A%20Bug&body="))
}

@Test func cacheAvoidsDownloads() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    var tags: [String?] = []
    func fetch(maxAge: TimeInterval, code: Int, body: String = "", isPage: Bool = false) async throws -> String {
        let data = try await Web.cached("https://a.de/x", file: "x", maxAge: maxAge, folder: folder) { request in
            tags.append(request.value(forHTTPHeaderField: "If-None-Match"))
            return (Data((isPage ? "<html>" : "[\"\(body)\"]").utf8), HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: ["ETag": "t-\(body)"])!)
        }
        return String(decoding: data, as: UTF8.self).filter(\.isLetter)
    }
    #expect(try await fetch(maxAge: 60, code: 200, body: "eins") == "eins")
    #expect(try await fetch(maxAge: 60, code: 200, body: "zwei") == "eins")   // jung genug, keine Anfrage
    #expect(tags == [nil])
    #expect(try await fetch(maxAge: 0, code: 304) == "eins")
    #expect(try await fetch(maxAge: 0, code: 200, body: "zwei") == "zwei")
    #expect(tags == [nil, "t-eins", "t-eins"])
    await #expect(throws: SourceError.self) { try await fetch(maxAge: 0, code: 500) }
    #expect(try await fetch(maxAge: 60, code: 500) == "zwei")
    // Eine Fehlerseite mit Antwort 200 ersetzt die Kopie nicht.
    #expect(try await fetch(maxAge: 0, code: 200, isPage: true) == "zwei")
    #expect(try await fetch(maxAge: 60, code: 500) == "zwei")
}

@Test func watcherReportsChangesInSubfolders() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let inner = folder.appending(path: "Test.app/Contents")
    try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let (stream, continuation) = AsyncStream.makeStream(of: Bool.self)
    let watcher = FolderWatcher([folder.path], latency: 0.1) { continuation.yield(true) }
    _ = Task {
        try await Task.sleep(for: .milliseconds(300))
        try Data("1".utf8).write(to: inner.appending(path: "Info.plist"))
        try await Task.sleep(for: .seconds(10))
        continuation.yield(false)
    }
    #expect(await stream.first { _ in true } == true)
    withExtendedLifetime(watcher) {}
}

private let notesFeed = """
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
<item><sparkle:version>1</sparkle:version><sparkle:shortVersionString>1.0</sparkle:shortVersionString><description>alt</description></item>
<item><sparkle:version>3</sparkle:version><sparkle:shortVersionString>1.2</sparkle:shortVersionString>
<description xml:lang="en"><![CDATA[<style>a{}</style><ul><li>Faster &amp; smaller</li></ul>]]></description>
<description xml:lang="de"><![CDATA[<ul><li>Schneller</li></ul>]]></description>
<description xml:lang="zh">x</description></item>
<item><sparkle:version>2</sparkle:version><sparkle:shortVersionString>1.1</sparkle:shortVersionString></item>
</channel></rss>
"""

@Test func sparkleNotesByLanguageAndVersion() throws {
    let newer = SparkleSource.newer(AppcastParser.parse(Data(notesFeed.utf8)), app: app("1.0", "1"))
    #expect(newer.map(\.version) == ["1.2", "1.1"])
    #expect(AppcastItem.pick(newer[0].notes, .de)?.contains("Schneller") == true)
    let english = try #require(AppcastItem.pick(newer[0].notes, .en))
    #expect(ReleaseNotes.plain(html: english).trimmingCharacters(in: .whitespacesAndNewlines) == "• Faster & smaller")
}

@Test func notesStopAtInstalledVersion() throws {
    let link = try #require(URL(string: "https://example.org/notes.html"))
    let html = "<html><h2>Version 2.1</h2><ul><li>Neu</li><li>Behoben seit 2.0</li></ul><h2>Version 2.0</h2><p>Alt</p></html>"
    let notes = try #require(SparkleSource.page(html, link: link, installed: "2.0.0"))
    #expect(notes.text.contains("Alt"))   // Andere Schreibweise der Version: lieber zu viel zeigen
    let cut = ReleaseNotes.cut("Version 2.1\n• Neu\nVersion 2.0\nAlt", at: "2.0")
    #expect(cut == "Version 2.1\n• Neu")
}

@Test func longNotesAreTruncated() throws {
    let notes = try #require(ReleaseNotes.make(String(repeating: "Eine Zeile\n", count: 400)))
    #expect(notes.isTruncated && notes.text.count <= ReleaseNotes.limit && notes.text.hasSuffix("Eine Zeile"))
    #expect(ReleaseNotes.make(" \n ") == nil)
}

@Test func storeNotesNeedMatchingVersion() {
    let page = #"{"text":"Neu:\n\u2022 \"A\"","style":"overview","primarySubtitle":"Version 4.4.0","secondarySubtitle":"x"}"#
    #expect(AppStoreSource.releaseNotes(inPage: page, version: "4.4.0") == "Neu:\n• \"A\"")
    #expect(AppStoreSource.releaseNotes(inPage: page, version: "4.4.1") == nil)
}

@Test func ownNotesInOneLanguage() {
    func release(_ tag: String, _ body: String, prerelease: Bool = false) -> GitHubSource.Notes { .init(tag_name: tag, body: body, prerelease: prerelease, draft: false) }
    let releases = [release("v0.5", "Beta", prerelease: true), release("v0.4", "## Neu\r\n- **A**\r\n\r\n---\r\n\r\n## New\r\n- [B](https://x.y)"), release("v0.3", "alt")]
    #expect(GitHubSource.releaseNotes(releases, installed: "0.3", language: .de, isOwn: true) == "Neu\n• A")
    #expect(GitHubSource.releaseNotes(releases, installed: "0.3", language: .en, isOwn: true) == "New\n• B")
}

@Test func ownAppHasFixedSource() {
    guard case .github(let repo) = SourceList.bundled[app("0.3.0", id: AppInventory.ownID)] else { Issue.record("keine Quelle"); return }
    #expect(repo == "Diavolezza/Appmeister")
    let finding = Finding(source: .github, confidence: .high, latest: "0.4", isNewer: true, link: "https://github.com/\(repo)/releases/tag/v0.4")
    #expect(ReleaseNotes.isAvailable(for: AppReport(app: app("0.3.0"), findings: [finding])))
    #expect(!ReleaseNotes.isAvailable(for: AppReport(app: app("0.3.0"), findings: [Finding(source: .caskCatalog, confidence: .high, latest: "2", isNewer: true)])))
}

/// coconutBattery am 30.12.2026
@Test(arguments: [
    ("4.6.0t", "603", "4.6.0t (605)", true),    // Testversion, der eigene Build steht nicht mehr in der Liste
    ("4.6.0t", "605", "4.6.0t", false),
    ("4.5.1b", "527", "4.5.1b", false),         // Betaversion: Der Kanal „testing“ zählt nicht.
    ("4.5.0", "522", "4.5.0", false),           // fertige Version
    ("4.5.0b", "519", "4.5.0", true),
])
func preReleaseStaysInItsChannel(version: String, build: String, latest: String, newer: Bool) throws {
    func item(_ build: String, _ version: String, _ channel: String? = nil) -> AppcastItem { AppcastItem(build: build, version: version, channel: channel) }
    let items = [item("605", "4.6.0t", "testing"), item("527", "4.5.1b", "beta"), item("522", "4.5.0"), item("519", "4.5.0b", "beta")]
    let finding = try #require(SparkleSource.evaluate(items, app: app(version, build)))
    #expect(finding.latest == latest && finding.isNewer == newer)
    #expect((finding.channel != nil) == !latest.hasPrefix("4.5.0"))
}

@Test func brewChangesAreReadFromDisk() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    for path in ["Cellar/alt/1.0", "Cellar/neu/2.0_1", "Caskroom/app/3,1"] {
        try FileManager.default.createDirectory(at: root.appending(path: path), withIntermediateDirectories: true)
    }
    func item(_ name: String, _ latest: String, cask: Bool = false) -> BrewItem {
        BrewItem(name: name, installed: "1.0", latest: latest, isCask: cask, pinned: false)
    }
    let items = [item("alt", "2.0"), item("neu", "2.0_1"), item("weg", "2.0"), item("wer/tap/app", "3,1", cask: true), item("alt", "1.0")]
    let changed = Homebrew.changed(items, folders: ["Cellar", "Caskroom"].map { root.appending(path: $0).path })
    #expect(changed.map(\.token) == ["neu", "weg", "app"])
}

@Test func adoptionNeedsOneCaskWithTheSameVersion() throws {
    let catalog = try CaskCatalog(json: Data(casks.utf8))
    #expect(catalog.adoptable(app("3.02", name: "SilentKnight3", id: "co.eclecticlight.SilentKnight3")) == "silentknight")
    #expect(catalog.adoptable(app("3.01", name: "SilentKnight3", id: "co.eclecticlight.SilentKnight3")) == nil)
    #expect(catalog.adoptable(app("4.42", name: "Eclipse", id: "epp.package.jee")) == nil)
    let updating = try CaskCatalog(json: Data(casks.replacing(#""version":"3.02""#, with: #""version":"3.02","auto_updates":true"#).utf8))
    let needing = try CaskCatalog(json: Data(casks.replacing(#""version":"3.02""#, with: #""version":"3.02","depends_on":{"cask":["dotnet-sdk"]}"#).utf8))
    #expect(needing.adoptable(app("3.02", name: "SilentKnight3", id: "co.eclecticlight.SilentKnight3")) == nil)
    #expect(updating.adoptable(app("3.02", name: "SilentKnight3", id: "co.eclecticlight.SilentKnight3")) == nil)
}

@Test func casksInSubfoldersAreFound() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    for path in ["hex/3.9.1/Hex.app/Contents/Inner.app", "silentknight/3.02/sk302/SilentKnight3.app", "silentknight/.metadata/3.02/Alt.app"] {
        try FileManager.default.createDirectory(at: root.appending(path: "Caskroom/" + path), withIntermediateDirectories: true)
    }
    #expect(AppInventory.installedCasks(prefixes: [root.path]) == ["Hex.app": "hex", "SilentKnight3.app": "silentknight"])
}

@Test func doubtOnlyForWeakCatalogEntries() {
    let catalog = Finding(source: .caskCatalog, confidence: .medium, latest: "1")
    var older = catalog
    older.note = "älter"
    let vendor = Finding(source: .vendor, confidence: .high, latest: "1", note: "x")
    #expect(AppReport(app: app("1"), findings: [catalog]).doubt == nil)
    #expect(AppReport(app: app("2"), findings: [older]).doubt == "älter")
    #expect(AppReport(app: app("2"), findings: [older, vendor]).doubt == nil)
}

@Test func unreadableEntriesDoNotAffectOthers() throws {
    let brew = #"Hinweis\n{"formulae":[{"name":"a"},{"name":"jq","installed_versions":["1"],"current_version":"2","neu":1}]}"#
    #expect(try Homebrew.parse(Data(brew.replacing("\\n", with: "\n").utf8)).map(\.name) == ["jq"])
    #expect(throws: SourceError.self) { try Homebrew.parse(Data("{}".utf8)) }

    let casks = #"[7, {"token":"x"}, {"token":"hex","version":"2.0","name":"Hex","artifacts":["neu",{"app":["Hex.app"],"uninstall":{"quit":"de.hex"}}]}]"#
    let hex = InstalledApp(path: "/Applications/Hex.app", name: "Hex", bundleID: "de.hex", version: "1.0", build: "1")
    #expect(try CaskCatalog(json: Data(casks.utf8)).match(hex)?.confidence == .medium)
}

@Test func feedSystemNamesAreReadLeniently() {
    func isForMac(_ os: String) -> Bool? {
        AppcastParser.parse(Data("<rss xmlns:sparkle='s'><item><enclosure sparkle:version='2' sparkle:os='\(os)'/></item></rss>".utf8)).first?.isForMac
    }
    #expect(isForMac("macOS") == true)
    #expect(isForMac("osx") == true)
    #expect(isForMac("windows") == false)
}

@Test func identifiersAreEscapedInAddresses() {
    #expect(AppStoreSource.escaped("de.wanner-it.app_1") == "de.wanner-it.app_1")
    #expect(AppStoreSource.escaped("a b&c=ü") == "a%20b%26c%3D%C3%BC")
}

@Test func renamedAppIsFoundByIdentifierWithWildcard() throws {
    let casks = #"[{"token":"etcher","version":"2.1.12","name":["Etcher"],"artifacts":[{"uninstall":[{"quit":"io.balena.etcher.*"}]},{"app":["Etcher.app"]}]}]"#
    let old = InstalledApp(path: "/Applications/balenaEtcher.app", name: "balenaEtcher", bundleID: "io.balena.etcher", version: "2.1.6", build: "2.1.6")
    #expect(try CaskCatalog(json: Data(casks.utf8)).check(old)?.isNewer == true)
    #expect(SourceList.bundled[old] != nil)
}

@Test func selbstUpdateLehntFremdeAppsAb() throws {
    var rule: SecRequirement?
    #expect(SecRequirementCreateWithString(SelfUpdate.requirement as CFString, [], &rule) == errSecSuccess)
    #expect(!SelfUpdate.isGenuine(URL(filePath: "/System/Applications/Calculator.app")))
    #expect(throws: SourceError.self) {
        try SelfUpdate.check(URL(filePath: "/System/Applications/Calculator.app"), replacing: URL(filePath: "/System/Applications/Calculator.app"))
    }
}

@Test func selbstUpdateLehntBeschaedigteDateiAb() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    await #expect(throws: SourceError.self) { try await SelfUpdate.unpack(Data("kein Archiv".utf8), in: folder) }
}
