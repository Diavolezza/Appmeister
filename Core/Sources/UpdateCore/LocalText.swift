import Foundation

public enum Language: String, Codable, Sendable, CaseIterable {
    case de, en
}

/// Text in beiden Sprachen. Scan-Ergebnisse werden gespeichert und müssen nach einem Sprachwechsel lesbar bleiben.
public struct LocalText: Codable, Sendable, Hashable, ExpressibleByStringLiteral {
    public var de: String
    public var en: String

    public init(_ de: String, _ en: String) { self.de = de; self.en = en }
    public init(stringLiteral value: String) { self.init(value, value) }

    public init(from decoder: Decoder) throws {
        // Ältere Ergebnisse enthalten nur einen deutschen Text.
        if let text = try? decoder.singleValueContainer().decode(String.self) {
            self.init(text, text)
        } else {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            self.init(try values.decode(String.self, forKey: .de), try values.decode(String.self, forKey: .en))
        }
    }

    public subscript(_ language: Language) -> String { language == .de ? de : en }
}
