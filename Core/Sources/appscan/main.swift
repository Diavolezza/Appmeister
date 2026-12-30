import Foundation
import UpdateCore

// Gibt einen Scan im Terminal aus, zum Prüfen der Erkennung ohne Oberfläche.
// „appscan notes“ zeigt für jede App die Angaben des Herstellers zur neuesten Version.
let result = await Scanner(country: "de").scan()
if CommandLine.arguments.contains("notes") {
    for var report in result.apps {
        report.app.version = "0.1"; report.app.build = "0"
        for index in report.findings.indices { report.findings[index].isNewer = true }
        guard ReleaseNotes.isAvailable(for: report) else { continue }
        do {
            let notes = try await ReleaseNotes.load(for: report, language: .de, country: "de")
            print("=== \(report.app.name) \(notes?.isTruncated == true ? "gekürzt" : "") \(notes?.link?.absoluteString ?? "")\n\(notes?.text ?? "keine Angaben")")
        } catch { print("=== \(report.app.name) FEHLER \(error)") }
    }
    exit(0)
}
func pad(_ s: String, _ n: Int) -> String { s.padding(toLength: n, withPad: " ", startingAt: 0) }
for report in result.apps.sorted(by: { $0.status.rawValue < $1.status.rawValue }) {
    let sources = report.findings.map {
        "\($0.source.label.de)=\($0.error?.de ?? $0.latest ?? "?")\($0.isNewer ? "*" : "")[\($0.confidence.label.de)]\($0.note.map { " (\($0.de))" } ?? "")"
    }
    print(pad(report.status.rawValue, 12), pad(report.app.name, 24), pad(report.app.version ?? "-", 22), sources.joined(separator: "; "))
}
print("homebrew:", result.brewInstalled?.count ?? 0, "Pakete")
for item in result.brew { print("brew", item.name, item.installed, "->", item.latest) }
for warning in result.warnings { print("WARNUNG", warning.de) }
print(Dictionary(grouping: result.apps, by: \.status).map { "\($0.key.rawValue): \($0.value.count)" }.sorted().joined(separator: ", "))
