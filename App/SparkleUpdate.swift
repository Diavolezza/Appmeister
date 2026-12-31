import AppKit
import Sparkle
import UpdateCore

/// Aktualisiert eine fremde App über den Update-Baustein Sparkle, ohne sie zu öffnen.
/// Sparkle lädt die Version des Herstellers, prüft die Signatur und tauscht die App aus.
@MainActor
final class SparkleUpdate: NSObject {
    enum Outcome { case installed, afterQuit, failed(LocalText) }

    private let app: URL
    private let channel: String?
    private let feed: String?
    private var updater: SPUUpdater?
    private var continuation: CheckedContinuation<Outcome, Never>?
    private var isInstalled = false
    private var waitsForQuit = false
    private var error: LocalText?

    /// Ohne Schreibrecht würde Sparkle nach dem Mac-Passwort fragen.
    static func isPossible(for report: AppReport) -> Bool {
        report.decisive?.source == .sparkle && report.decisive?.isNewer == true && report.app.caskToken == nil
            && FileManager.default.isWritableFile(atPath: report.app.path)
            && FileManager.default.isWritableFile(atPath: (report.app.path as NSString).deletingLastPathComponent)
    }

    static func run(_ report: AppReport) async -> Outcome {
        await SparkleUpdate(report).run()
    }

    private init(_ report: AppReport) {
        app = URL(filePath: report.app.path)
        channel = report.decisive?.channel
        // Wie beim Scan: In älteren Apps steht oft noch `http`, das macOS hier nicht zulässt.
        feed = report.app.feedURL.map { $0.hasPrefix("http://") && !$0.hasPrefix("http://localhost") ? "https" + $0.dropFirst(4) : $0 }
    }

    private func run() async -> Outcome {
        guard let bundle = Bundle(url: app) else { return .failed(LocalText("Die App ist nicht lesbar.", "The app cannot be read.")) }
        let updater = SPUUpdater(hostBundle: bundle, applicationBundle: bundle, userDriver: self, delegate: self)
        self.updater = updater
        defer { self.updater = nil }   // Danach darf Sparkle keine eigenen Prüfungen für diese App planen.
        do { try updater.start() } catch { return .failed(Self.text(error)) }
        return await withCheckedContinuation {
            continuation = $0
            updater.checkForUpdates()
        }
    }

    private func finish(_ error: Error?) {
        guard let continuation else { return }
        self.continuation = nil
        if isInstalled {
            continuation.resume(returning: .installed)
        } else if waitsForQuit {
            continuation.resume(returning: .afterQuit)
        } else {
            continuation.resume(returning: .failed(self.error ?? error.map(Self.text) ?? Self.useApp))
        }
    }

    private static let useApp = LocalText("Das Update ließ sich hier nicht installieren. Bitte die App öffnen und dort aktualisieren.",
                                          "The update could not be installed here. Please open the app and update it there.")

    private static func text(_ error: Error) -> LocalText {
        let error = error as NSError
        if error.domain == SUSparkleErrorDomain {
            // Die eigentliche Ursache steckt oft in einem allgemeineren Fehler.
            let causes = sequence(first: error) { $0.userInfo[NSUnderlyingErrorKey] as? NSError }.map { SUError(rawValue: OSStatus($0.code)) }
            if causes.contains(.installationWriteNoPermissionError) { return notAllowed }
            if causes.contains(.signatureError) || causes.contains(.validationError) {
                return LocalText("Die geladene Datei ist nicht richtig signiert und wurde deshalb nicht installiert. Bitte die App öffnen und dort aktualisieren.",
                                 "The downloaded file is not signed correctly and was therefore not installed. Please open the app and update it there.")
            }
            if causes.contains(.downloadError) || causes.contains(.appcastError) {
                return LocalText("Das Laden ist fehlgeschlagen. Bitte die Internetverbindung prüfen und es noch einmal versuchen.",
                                 "The download failed. Please check your internet connection and try again.")
            }
            if causes.contains(.noUpdateError) {
                return LocalText("Der Hersteller bietet dieses Update hier nicht an. Bitte die App öffnen und dort nachsehen.",
                                 "The vendor does not offer this update here. Please open the app and check there.")
            }
        }
        let detail = error.localizedDescription
        return LocalText("\(useApp.de)\n\(detail)", "\(useApp.en)\n\(detail)")
    }

    static let notAllowed = LocalText("Appmeister durfte die App nicht ändern. Bitte Appmeister in der App-Verwaltung erlauben und es dann noch einmal versuchen.",
                                      "Appmeister was not allowed to change the app. Please allow Appmeister under App Management, then try again.")

    private var isRunning: Bool { NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.path == app.path } }
}

extension SparkleUpdate: SPUUpdaterDelegate {
    func allowedChannels(for updater: SPUUpdater) -> Set<String> { channel.map { [$0] } ?? [] }

    func feedURLString(for updater: SPUUpdater) -> String? { feed }

    /// Ob die App selbst nach Updates suchen darf, entscheidet der Benutzer dort.
    func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool { false }

    func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool { false }

    func updater(_ updater: SPUUpdater, shouldDownloadReleaseNotesForUpdate updateItem: SUAppcastItem) -> Bool { false }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem, updateCheck: SPUUpdateCheck) throws {
        if item.isMajorUpgrade {
            error = LocalText("Diese Version ist eine größere Umstellung und kostet womöglich etwas. Bitte die App öffnen und dort entscheiden.",
                              "This version is a major upgrade and may have to be paid for. Please open the app and decide there.")
        } else if item.isInformationOnlyUpdate || item.installationType != "application" {
            error = Self.useApp   // Installationspakete brauchen das Mac-Passwort.
        }
        if error != nil { throw CocoaError(.userCancelled) }
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) { finish(error) }
}

extension SparkleUpdate: SPUUserDriver {
    func show(_ request: SPUUpdatePermissionRequest) async -> SUUpdatePermissionResponse {
        SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false)
    }

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState) async -> SPUUserUpdateChoice { .install }

    func showReadyToInstallAndRelaunch() async -> SPUUserUpdateChoice {
        guard isRunning else { return .install }
        waitsForQuit = true   // Sparkle installiert, sobald die App beendet ist.
        return .dismiss
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool) async { isInstalled = true }

    func showUpdateNotFoundWithError(_ error: any Error) async {}
    func showUpdaterError(_ error: any Error) async {}
    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}
    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}
    func showDownloadInitiated(cancellation: @escaping () -> Void) {}
    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {}
    func showDownloadDidReceiveData(ofLength length: UInt64) {}
    func showDownloadDidStartExtractingUpdate() {}
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {}
    func dismissUpdateInstallation() {}
}
