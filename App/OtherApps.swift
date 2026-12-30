import SwiftUI
import UpdateCore

/// Weitere Apps desselben Entwicklers, unaufdringlich am Ende der Einstellungen und der Hilfe
struct OtherApp: Identifiable {
    let id: String   // Kennung im App Store
    let name: String
    let icon: String
    let subtitle: LocalText

    var url: URL { URL(string: "https://apps.apple.com/app/id\(id)")! }

    static let all = [
        OtherApp(id: "6826591590", name: "Wortuhr", icon: "AppWortuhr",
                 subtitle: LocalText("Die Uhrzeit in Worten, für iPhone, iPad und Mac", "The time in words, for iPhone, iPad and Mac")),
        OtherApp(id: "6825708987", name: "CreepSmash", icon: "AppCreepSmash",
                 subtitle: LocalText("Tower Defense für 1 bis 4 Spieler, für iPhone, iPad und Mac", "Tower defense for 1 to 4 players, for iPhone, iPad and Mac")),
        OtherApp(id: "6840569304", name: "Puzzleknecht", icon: "AppPuzzleknecht",
                 subtitle: LocalText("Wo gehört das Puzzleteil hin? Für das iPhone", "Where does this jigsaw piece go? For iPhone")),
    ]
}

struct OtherAppsSection: View {
    var body: some View {
        Section(t("Weitere Apps vom selben Entwickler", "More apps by the same developer")) {
            ForEach(OtherApp.all) { app in
                Link(destination: app.url) {
                    HStack(spacing: 12) {
                        Image(app.icon).resizable().frame(width: 32, height: 32)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: app.name).foregroundStyle(.primary)
                            Text(t(app.subtitle)).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right").font(.footnote).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(t("Öffnet den App Store", "Opens the App Store"))
            }
        }
    }
}
