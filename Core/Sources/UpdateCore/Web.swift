import Foundation

struct SourceError: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}

enum Web {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.httpAdditionalHeaders = ["User-Agent": "OSXAppUpdater/1.0"]
        return URLSession(configuration: config)
    }()

    static func get(_ text: String) async throws -> Data {
        // http wird von macOS blockiert, viele alte Adressen antworten aber auch über https.
        let address = text.hasPrefix("http://") ? "https://" + text.dropFirst(7) : text
        guard let url = URL(string: address) else { throw SourceError("Ungültige Adresse") }
        do {
            let (data, response) = try await session.data(from: url)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { throw SourceError("Antwort \(code) von \(url.host() ?? address)") }
            return data
        } catch let error as URLError {
            throw SourceError("\(url.host() ?? address): \(error.localizedDescription)")
        }
    }
}
