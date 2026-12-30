import AppKit

public enum AppInventory {
    /// Mitgelieferte Hilfsprogramme, die mit ihrer Haupt-App aktualisiert werden
    static let helperIDs: Set<String> = [
        "com.adobe.distiller", "com.adobe.CCXProcess", "com.adobe.accmac",
        "com.adobe.cc.Adobe-Creative-Cloud-Diagnostics", "com.logi.pluginservice",
        "com.anthropic.claude-code-url-handler", "org.python.PythonLauncher",
    ]

    /// Diese App selbst. Ihre Quelle steht fest im Programm, damit sie auch bei einer älteren Quellenliste bekannt ist.
    public static let ownID = "de.wanner-it.osxappupdater"
    static let ownRepository = "Diavolezza/Appmeister"

    public static func scan(roots: [String] = ["/Applications", NSHomeDirectory() + "/Applications"],
                            brewPrefixes: [String] = ["/opt/homebrew", "/usr/local"]) -> [InstalledApp] {
        let casks = installedCasks(prefixes: brewPrefixes)
        var paths: [String] = []
        for root in roots { collect(root, depth: 0, into: &paths) }
        return paths.compactMap { path in
            guard var app = read(path) else { return nil }
            app.caskToken = casks[(path as NSString).lastPathComponent]
            return app
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func collect(_ dir: String, depth: Int, into paths: inout [String]) {
        let fm = FileManager.default
        for entry in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where !entry.hasPrefix(".") {
            let path = dir + "/" + entry
            if entry.hasSuffix(".app") {
                paths.append(path)
            } else if depth < 3, !["framework", "bundle", "plugin"].contains((entry as NSString).pathExtension),
                      let type = try? fm.attributesOfItem(atPath: path)[.type] as? FileAttributeType, type == .typeDirectory {
                collect(path, depth: depth + 1, into: &paths)
            }
        }
    }

    static func read(_ path: String) -> InstalledApp? {
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        if let app = readIOSApp(path, name: name) { return app }
        guard let info = plist(path + "/Contents/Info.plist"),
              let bundleID = info["CFBundleIdentifier"] as? String,
              !helperIDs.contains(bundleID),
              !bundleID.hasPrefix("com.google.Chrome.app."),   // Verknüpfungen auf Webseiten
              !name.contains("Uninstaller") else { return nil }

        var app = InstalledApp(path: path, name: name, bundleID: bundleID,
                               version: info["CFBundleShortVersionString"] as? String,
                               build: info["CFBundleVersion"] as? String)
        let fm = FileManager.default
        switch bundleID {
        case "Cisco-Systems.Spark": use(webexVersion(), in: &app)
        case "com.adobe.acc.AdobeCreativeCloud": use(AdobeVersion.creativeCloud(), in: &app)
        case "com.hnc.Discord":
            use(discordVersion(paths: NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID).map(\.path)), in: &app)
        default: break
        }
        app.hasStoreReceipt = fm.fileExists(atPath: path + "/Contents/_MASReceipt/receipt")
        app.isSystem = bundleID == "com.apple.Safari"
        // Manche Apps setzen die Adresse erst zur Laufzeit. Sie steht dann in den Einstellungen der App.
        app.feedURL = (info["SUFeedURL"] as? String)
            ?? (CFPreferencesCopyAppValue("SUFeedURL" as CFString, bundleID as CFString) as? String)
        if let text = try? String(contentsOfFile: path + "/Contents/Resources/app-update.yml", encoding: .utf8) {
            app.electronConfig = SimpleYAML.topLevel(text)
        }
        return app
    }

    /// Webex lädt Updates in den Benutzerordner und startet sie von dort. Im Programme-Ordner bleibt die alte Version liegen.
    static func webexVersion(file: String = NSHomeDirectory() + "/Library/Application Support/Cisco Spark/version.txt") -> String? {
        try? String(contentsOfFile: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Discord startet Updates aus "discord/app-0.0.429" im Benutzerordner. macOS schützt den Ordner vor anderen Apps,
    /// kennt aber die Pfade der Kopien, und die enthalten die Version.
    static func discordVersion(paths: [String]) -> String? {
        paths.compactMap { $0.firstMatch(of: /\/discord\/app-([0-9.]+)\//).map { String($0.1) } }
            .compactMap { text in AppVersion(text).map { (text, $0) } }
            .max { $0.1 < $1.1 }?.0
    }

    /// Übernimmt die tatsächlich laufende Version, wenn sie neuer ist als die im Info.plist.
    static func use(_ running: String?, in app: inout InstalledApp) {
        guard let running, let new = AppVersion(running), let old = app.version.flatMap({ AppVersion($0) }), new > old else { return }
        app.version = running
        app.build = running
    }

    /// iPhone- und iPad-Apps liegen in einem Ordner "Wrapper" und haben kein eigenes Info.plist.
    private static func readIOSApp(_ path: String, name: String) -> InstalledApp? {
        guard let meta = plist(path + "/Wrapper/iTunesMetadata.plist"),
              let itemID = meta["itemId"] as? Int else { return nil }
        let wrapped = plist(path + "/WrappedBundle/Info.plist")
        var app = InstalledApp(path: path, name: name,
                               bundleID: meta["softwareVersionBundleId"] as? String ?? "",
                               version: wrapped?["CFBundleShortVersionString"] as? String
                                   ?? meta["bundleShortVersionString"] as? String,
                               build: wrapped?["CFBundleVersion"] as? String)
        app.iosItemID = itemID
        return app
    }

    /// Name der App -> Cask-Token, gelesen aus dem Caskroom
    static func installedCasks(prefixes: [String]) -> [String: String] {
        let fm = FileManager.default
        var result: [String: String] = [:]
        for prefix in prefixes {
            let room = prefix + "/Caskroom"
            for token in (try? fm.contentsOfDirectory(atPath: room)) ?? [] {
                for version in (try? fm.contentsOfDirectory(atPath: "\(room)/\(token)")) ?? [] where version != ".metadata" {
                    for item in appNames(in: "\(room)/\(token)/\(version)", depth: 2) { result[item] = token }
                }
            }
        }
        return result
    }

    /// Manche Casks legen die App in einen Unterordner, zum Beispiel „sk302/SilentKnight3.app“.
    private static func appNames(in folder: String, depth: Int) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(at: URL(filePath: folder), includingPropertiesForKeys: [.isDirectoryKey])) ?? []).flatMap { item in
            if item.pathExtension == "app" { return [item.lastPathComponent] }
            guard depth > 0, (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return [String]() }
            return appNames(in: item.path, depth: depth - 1)
        }
    }

    private static func plist(_ path: String) -> [String: Any]? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }
}

enum SimpleYAML {
    /// Liest nur "schluessel: wert" auf oberster Ebene. Mehr enthalten die Update-Dateien von Electron nicht.
    static func topLevel(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            guard let first = line.first, first.isLetter, let colon = line.firstIndex(of: ":") else { continue }
            let value = line[line.index(after: colon)...]
                .trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
            if !value.isEmpty { result[String(line[..<colon])] = value }
        }
        return result
    }
}
