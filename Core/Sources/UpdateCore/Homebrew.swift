import Foundation

public enum Homebrew {
    static func executable() -> String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Hier legt brew die installierten Versionen ab, je Paket ein Ordner.
    public static var folders: [String] {
        guard let brew = executable() else { return [] }
        let prefix = URL(filePath: brew).deletingLastPathComponent().deletingLastPathComponent()
        return ["Cellar", "Caskroom"].map { prefix.appending(path: $0).path }
    }

    /// Veraltete Pakete, deren neue Version schon auf der Festplatte liegt oder die entfernt wurden. brew läuft dafür nicht.
    public static func changed(_ items: [BrewItem], folders: [String] = folders) -> [BrewItem] {
        items.filter { item in
            guard item.isOutdated, let folder = folders.first(where: { $0.hasSuffix(item.isCask ? "/Caskroom" : "/Cellar") }) else { return false }
            let versions = try? FileManager.default.contentsOfDirectory(atPath: folder + "/" + item.token)
            return versions?.contains(item.latest) ?? true
        }
    }

    /// Liest nur: `brew outdated` installiert nichts, frischt aber bei Bedarf den eigenen Paketindex auf.
    static func outdated(brew: String) async throws -> [BrewItem] {
        let data = try await run(brew, ["outdated", "--json=v2", "--greedy"])
        return try parse(data)
    }

    static func installed(brew: String) async throws -> [BrewItem] {
        async let formulae = run(brew, ["list", "--formula", "--versions"])
        async let casks = run(brew, ["list", "--cask", "--versions"])
        return try await parseList(formulae, isCask: false) + parseList(casks, isCask: true)
    }

    /// Aktualisiert ein Paket. Die Ausgabe läuft in eine Datei, damit brew auch nach dem Beenden der App fertig wird.
    static func upgrade(_ item: BrewItem, brew: String) async throws {
        try await change(["upgrade", item.isCask ? "--cask" : "--formula", item.name], brew: brew)
    }

    /// Homebrew lädt den Cask, vergleicht die Versionen und lässt die vorhandene App an ihrem Platz.
    static func adopt(_ cask: String, brew: String) async throws {
        try await change(["install", "--cask", "--adopt", cask], brew: brew)
    }

    private static func change(_ arguments: [String], brew: String) async throws {
        let log = FileManager.default.temporaryDirectory.appending(path: "brew-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: log) }
        do {
            _ = try await run(brew, arguments, timeout: 3600, log: log)
        } catch {
            throw failure(log: (try? String(contentsOf: log, encoding: .utf8)) ?? "") ?? SourceError.wrap(error)
        }
    }

    public static let notAllowed = LocalText(
        "Homebrew durfte die App nicht ändern. Bitte Appmeister in der App-Verwaltung erlauben und es dann noch einmal versuchen. Hilft das nicht, den Befehl kopieren und im Terminal ausführen.",
        "Homebrew was not allowed to change the app. Please allow Appmeister under App Management, then try again. If that does not help, copy the command and run it in Terminal.")

    /// Macht aus der Ausgabe von brew eine kurze Meldung.
    static func failure(log: String) -> SourceError? {
        if log.contains("sudo: a terminal is required") || log.contains("sudo: a password is required") {
            if log.contains("/usr/sbin/installer") {
                return SourceError("Dieses Paket braucht dein Mac-Passwort. Bitte den Befehl kopieren und im Terminal ausführen.",
                                   "This package needs your Mac password. Please copy the command and run it in Terminal.")
            }
            // brew fragt auch dann nach dem Passwort, wenn macOS nur die Änderung an einer fremden App verhindert hat.
            return SourceError(notAllowed.de, notAllowed.en)
        }
        guard let line = log.split(separator: "\n").last(where: { $0.hasPrefix("Error: ") }) else { return nil }
        return SourceError(String(line.dropFirst(7)))
    }

    /// Eine Zeile je Paket: Name, dann alle installierten Versionen
    static func parseList(_ data: Data, isCask: Bool) -> [BrewItem] {
        String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ").map(String.init)
            guard parts.count > 1, let version = parts.last else { return nil }
            return BrewItem(name: parts[0], installed: version, latest: version, isCask: isCask, pinned: false)
        }
    }

    /// Ersetzt veraltete Pakete durch die Angaben aus `brew outdated`. Dort steht der Name manchmal mit Tap davor.
    static func merge(_ installed: [BrewItem], outdated: [BrewItem]) -> [BrewItem] {
        installed.map { item in
            outdated.first { $0.isCask == item.isCask && $0.token == item.name } ?? item
        }
    }

    static func parse(_ data: Data) throws -> [BrewItem] {
        struct Item: Decodable {
            let name: String
            let installed_versions: [String]
            let current_version: String
            let pinned: Bool?
        }
        // Ein unverständlicher Eintrag soll die übrigen nicht mitreißen.
        struct Failable: Decodable {
            let item: Item?
            init(from decoder: Decoder) { item = try? Item(from: decoder) }
        }
        struct Output: Decodable { let formulae: [Failable]?; let casks: [Failable]? }
        // Vor dem JSON können Meldungen stehen, etwa zum Auffrischen des Index.
        guard let start = data.firstIndex(of: UInt8(ascii: "{")) else { throw SourceError("brew lieferte keine Daten", "brew returned no data") }
        let output = try JSONDecoder().decode(Output.self, from: data[start...])
        guard output.formulae != nil || output.casks != nil else { throw SourceError("brew lieferte keine Daten", "brew returned no data") }
        func items(_ list: [Failable]?, cask: Bool) -> [BrewItem] {
            (list ?? []).compactMap(\.item).map {
                BrewItem(name: $0.name, installed: $0.installed_versions.last ?? "", latest: $0.current_version,
                         isCask: cask, pinned: $0.pinned ?? false)
            }
        }
        return items(output.formulae, cask: false) + items(output.casks, cask: true)
    }

    private static func run(_ path: String, _ arguments: [String], timeout: TimeInterval = 180, log: URL? = nil) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(filePath: path)
                process.arguments = arguments
                var environment = ProcessInfo.processInfo.environment
                environment["HOMEBREW_NO_ENV_HINTS"] = "1"
                environment["PATH"] = (path as NSString).deletingLastPathComponent + ":/usr/bin:/bin:/usr/sbin:/sbin"
                process.environment = environment
                let output = Pipe()
                if let log {
                    FileManager.default.createFile(atPath: log.path, contents: nil)
                    let file = try? FileHandle(forWritingTo: log)
                    process.standardOutput = file
                    process.standardError = file
                } else {
                    process.standardOutput = output
                    process.standardError = FileHandle.nullDevice
                }
                process.standardInput = FileHandle.nullDevice
                do {
                    try process.run()
                    let watchdog = DispatchWorkItem { process.terminate() }
                    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
                    let data = log == nil ? output.fileHandleForReading.readDataToEndOfFile() : Data()
                    process.waitUntilExit()
                    watchdog.cancel()
                    if process.terminationStatus == 0 {
                        continuation.resume(returning: data)
                    } else {
                        continuation.resume(throwing: SourceError("brew wurde mit Fehler \(process.terminationStatus) beendet", "brew exited with error \(process.terminationStatus)"))
                    }
                } catch {
                    continuation.resume(throwing: SourceError("brew ließ sich nicht starten", "brew could not be started"))
                }
            }
        }
    }
}
