import Foundation
import Observation
import UpdateCore

@MainActor @Observable
final class Localization {
    static let shared = Localization()

    /// nil: Sprache des Systems
    var choice: Language? {
        didSet {
            UserDefaults.standard.set(choice?.rawValue, forKey: "language")
            // Die Standardmenüs von macOS richten sich beim Start nach dieser Einstellung.
            if let choice {
                UserDefaults.standard.set([choice.rawValue], forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            }
        }
    }

    var language: Language { choice ?? Self.system }
    var locale: Locale { Locale(languageCode: .init(language.rawValue), languageRegion: Locale.current.region) }

    private init() { choice = UserDefaults.standard.string(forKey: "language").flatMap(Language.init) }

    /// Deutsch, wenn es in den Systemeinstellungen vor Englisch steht
    private static var system: Language {
        let global = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
        return (global ?? Locale.preferredLanguages).lazy.compactMap { Language(rawValue: String($0.prefix(2))) }.first ?? .en
    }
}

@MainActor func t(_ de: String, _ en: String) -> String { t(LocalText(de, en)) }
@MainActor func t(_ text: LocalText) -> String { text[Localization.shared.language] }
