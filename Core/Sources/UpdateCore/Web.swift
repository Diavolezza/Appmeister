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
        config.urlCache = nil
        config.httpAdditionalHeaders = ["User-Agent": "Appmeister/1.0"]
        return URLSession(configuration: config)
    }()

    static let cacheFolder = URL.cachesDirectory.appending(path: "Appmeister")

    /// Jüngere Kopien als `maxAge` werden ohne Anfrage verwendet. Danach wird nur geladen, was sich geändert hat.
    static func cached(_ address: String, file name: String, maxAge: TimeInterval, folder: URL = cacheFolder,
                       load: (URLRequest) async throws -> (Data, HTTPURLResponse) = load) async throws -> Data {
        guard let url = URL(string: address) else { throw SourceError("Ungültige Adresse", "Invalid address") }
        let file = folder.appending(path: name), tag = file.appendingPathExtension("etag")
        let copy = try? Data(contentsOf: file)
        if let copy, let date = try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date,
           (0..<maxAge).contains(Date.now.timeIntervalSince(date)) { return copy }

        var request = URLRequest(url: url)
        if copy != nil, let etag = try? String(contentsOf: tag, encoding: .utf8) { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        let (data, response) = try await load(request)
        if response.statusCode == 304, let copy {
            try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: file.path)
            return copy
        }
        try check(response, url)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: tag)   // Die Kennung darf nie zu einer anderen Kopie gehören.
        if (try? data.write(to: file, options: .atomic)) != nil {
            try? response.value(forHTTPHeaderField: "ETag")?.write(to: tag, atomically: true, encoding: .utf8)
        }
        return data
    }

    static func load(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw SourceError("Keine Antwort", "No response") }
            return (data, response)
        } catch let error as URLError {
            throw SourceError("\(request.url?.host() ?? ""): \(error.localizedDescription)")
        }
    }

    private static func check(_ response: HTTPURLResponse, _ url: URL) throws {
        let code = response.statusCode
        guard code == 200 else { throw SourceError("Antwort \(code) von \(url.host() ?? "")", "Response \(code) from \(url.host() ?? "")") }
    }

    static func get(_ text: String) async throws -> Data {
        // http wird von macOS blockiert, viele alte Adressen antworten aber auch über https.
        let address = text.hasPrefix("http://") ? "https://" + text.dropFirst(7) : text
        guard let url = URL(string: address) else { throw SourceError("Ungültige Adresse", "Invalid address") }
        let (data, response) = try await load(URLRequest(url: url))
        try check(response, url)
        return data
    }
}
