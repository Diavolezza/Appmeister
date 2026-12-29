import Foundation

struct SourceError: Error, CustomStringConvertible {
    let text: LocalText
    var description: String { text.de }
    init(_ de: String, _ en: String) { text = LocalText(de, en) }
    init(_ text: String) { self.init(text, text) }
    static func wrap(_ error: Error) -> SourceError {
        let text = text(of: error)
        return SourceError(text.de, text.en)
    }
    /// Fehler anderer Bibliotheken liegen nur in einer Sprache vor.
    static func text(of error: Error) -> LocalText {
        (error as? SourceError)?.text ?? LocalText(error.localizedDescription, error.localizedDescription)
    }
}

enum Web {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.httpAdditionalHeaders = ["User-Agent": "Appmeister/1.0"]
        return URLSession(configuration: config)
    }()

    static func get(_ text: String) async throws -> Data {
        // http wird von macOS blockiert, viele alte Adressen antworten aber auch über https.
        let address = text.hasPrefix("http://") ? "https://" + text.dropFirst(7) : text
        guard let url = URL(string: address) else { throw SourceError("Ungültige Adresse", "Invalid address") }
        do {
            let (data, response) = try await session.data(from: url)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { throw SourceError("Antwort \(code) von \(url.host() ?? address)", "Response \(code) from \(url.host() ?? address)") }
            return data
        } catch let error as URLError {
            throw SourceError("\(url.host() ?? address): \(error.localizedDescription)")
        }
    }
}
