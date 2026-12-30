import Foundation
import Security

/// Tauscht Appmeister gegen die neueste Version von GitHub aus. Die laufende App muss danach neu gestartet werden.
public enum SelfUpdate {
    private struct Release: Decodable {
        struct Asset: Decodable { let name: String; let browser_download_url: String }
        let assets: [Asset]
    }

    /// Nur eine App mit dieser Kennung, vom selben Entwickler signiert und von Apple beglaubigt, darf an die Stelle der alten.
    static let requirement = """
        anchor apple generic and identifier "\(AppInventory.ownID)" and certificate leaf[subject.OU] = "H2TPCP2Q8W" \
        and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and notarized
        """

    public static func install(over target: URL) async throws(UpdateFailure) {
        do {
            let files = FileManager.default
            // macOS startet geladene Apps manchmal aus einem schreibgeschützten Ordner, solange sie nicht verschoben wurden.
            guard !target.path.contains("/AppTranslocation/"), files.isWritableFile(atPath: target.deletingLastPathComponent().path) else {
                throw SourceError("Appmeister darf in diesem Ordner nichts ändern. Bitte die App in den Programme-Ordner legen oder die neue Version von der Webseite laden.",
                                  "Appmeister cannot change anything in this folder. Please move the app to the Applications folder or download the new version from the website.")
            }
            let release = try JSONDecoder().decode(Release.self, from: await Web.get("https://api.github.com/repos/\(AppInventory.ownRepository)/releases/latest"))
            guard let asset = release.assets.first(where: { $0.name.hasSuffix(".zip") }) else {
                throw SourceError("Die Datei zur neuen Version fehlt noch auf GitHub. Bitte später noch einmal versuchen.",
                                  "The file for the new version is not on GitHub yet. Please try again later.")
            }
            let archive = try await Web.get(asset.browser_download_url)

            // Der Ordner liegt auf demselben Laufwerk wie die App, der Austausch ist dann nur ein Umbenennen.
            let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true)
            defer { try? files.removeItem(at: folder) }
            let new = try await unpack(archive, in: folder)
            try check(new, replacing: target)
            _ = try files.replaceItemAt(target, withItemAt: new)
        } catch {
            throw UpdateFailure(text: SourceError.text(of: error))
        }
    }

    static func unpack(_ archive: Data, in folder: URL) async throws -> URL {
        let zip = folder.appending(path: "neu.zip")
        try archive.write(to: zip)
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", zip.path, folder.path]
        process.standardError = FileHandle.nullDevice
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { _ in continuation.resume() }
            do { try process.run() } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        let app = folder.appending(path: "Appmeister.app")
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: app.path) else {
            throw SourceError("Die geladene Datei ist beschädigt. Bitte noch einmal versuchen.", "The downloaded file is damaged. Please try again.")
        }
        return app
    }

    static func check(_ new: URL, replacing old: URL) throws {
        guard isGenuine(new) else {
            throw SourceError("Die geladene Datei ist nicht richtig signiert und wurde deshalb nicht installiert.",
                              "The downloaded file is not signed correctly and was therefore not installed.")
        }
        // Eine alte Version mit gültiger Signatur könnte bekannte Fehler zurückbringen.
        guard let latest = version(of: new), let installed = version(of: old), latest > installed else {
            throw SourceError("Die geladene Version ist nicht neuer als die installierte.", "The downloaded version is not newer than the installed one.")
        }
    }

    static func isGenuine(_ app: URL) -> Bool {
        var code: SecStaticCode?, rule: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(requirement as CFString, [], &rule) == errSecSuccess, let rule else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(code, flags, rule) == errSecSuccess
    }

    private static func version(of app: URL) -> AppVersion? {
        // Bundle würde die Angaben der laufenden App aus dem Speicher liefern.
        let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))
        return (info?["CFBundleShortVersionString"] as? String).flatMap { AppVersion($0) }
    }
}

public struct UpdateFailure: Error { public let text: LocalText }
