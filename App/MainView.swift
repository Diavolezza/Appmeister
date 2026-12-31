import SwiftUI
import UpdateCore

struct MainView: View {
    @Environment(AppModel.self) private var model
    @State private var filter: Filter? = .updates
    @State private var search = ""

    private var reports: [AppReport] { found(model.reports(filter ?? .updates)) }
    private var possible: [AppReport] { filter == .updates ? found(model.possible) : [] }
    private func found(_ reports: [AppReport]) -> [AppReport] {
        reports.filter { search.isEmpty || $0.app.name.localizedCaseInsensitiveContains(search) }
    }
    private var brew: [BrewItem] {
        let items = switch filter {
        case .updates, .all: model.brewItems
        case .homebrew: model.brewInstalled
        default: [BrewItem]()
        }
        return items.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        NavigationSplitView {
            List(model.visibleFilters, selection: $filter) { item in
                SidebarRow(item: item).badge(model.count(item))
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            Group {
                if filter == .statistics { StatisticsView(history: model.history) } else { list }
            }
            .navigationTitle((filter ?? .updates).title)
            .navigationSubtitle(subtitle)
            .modifier(MainToolbar())
        }
        .onChange(of: model.visibleFilters) { _, visible in
            if let filter, !visible.contains(filter) { self.filter = .updates }
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            if let failure = model.lastFailure {
                Label(t("Der Scan um \(time(failure)) Uhr ist fehlgeschlagen, vermutlich ohne Internet. Angezeigt wird das vorige Ergebnis.", "The scan at \(time(failure)) failed, probably because there was no internet connection. The previous result is shown."), systemImage: "wifi.exclamationmark")
                    .font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8).background(.yellow.opacity(0.2))
            }
            ForEach(model.result?.warnings ?? [], id: \.self) { warning in
                Label(t(warning), systemImage: "exclamationmark.triangle")
                    .font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8).background(.yellow.opacity(0.2))
            }
            content
        }
        .searchable(text: $search, prompt: filter == .homebrew ? t("Paket suchen", "Search packages") : t("App suchen", "Search apps"))
    }

    private func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Localization.shared.locale))
    }

    private var subtitle: String {
        if model.isScanning { return t("Scan läuft", "Scanning") }
        guard let date = model.result?.date else { return "" }
        return t("Letzter Scan: ", "Last scan: ") + date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Localization.shared.locale))
    }

    @ViewBuilder private var content: some View {
        if reports.isEmpty && brew.isEmpty && possible.isEmpty && (filter != .homebrew || adoptable.isEmpty) {
            if model.result == nil {
                ContentUnavailableView(t("Der erste Scan läuft", "First scan in progress"), systemImage: "arrow.clockwise")
            } else if !search.isEmpty {
                ContentUnavailableView.search(text: search)
            } else {
                ContentUnavailableView(filter == .updates ? t("Keine Updates gefunden", "No updates found") : t("Keine Einträge", "No entries"),
                                       systemImage: filter == .updates ? "checkmark.circle" : "tray")
            }
        } else if filter == .homebrew {
            brewList
        } else {
            List {
                if !reports.isEmpty {
                    Section { ForEach(reports) { AppRow(report: $0) } }
                } else if filter == .updates, brew.isEmpty, search.isEmpty {
                    Label(t("Keine sicheren Updates gefunden", "No confirmed updates found"), systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                if !brew.isEmpty {
                    Section(t("Homebrew-Pakete", "Homebrew packages")) { ForEach(brew) { BrewRow(item: $0) } }
                }
                if !possible.isEmpty {
                    Section {
                        ForEach(possible) { AppRow(report: $0) }
                        Text(t("Bitte in der App selbst nach Updates suchen. Bietet sie nichts an, hilft „Version überspringen“. Diese Apps zählen erst nach sieben Tagen als Update.", "Please check for updates in the app itself. If it offers none, use “Skip Version”. These apps count as updates only after seven days."))
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } header: {
                        Text(t("Möglicherweise neuer", "Possibly newer"))
                    }
                }
            }
        }
    }
}

struct SidebarRow: View {
    @Environment(AppModel.self) private var model
    let item: Filter

    var body: some View {
        HStack {
            Label(item.title, systemImage: item.symbol)
            Spacer(minLength: 4)
            if model.hasUpdates(item) {
                Circle().fill(.orange).frame(width: 9, height: 9)
                    .help(t("Hier gibt es Updates", "Updates available here"))
                    .accessibilityLabel(t("Updates vorhanden", "Updates available"))
            }
        }
    }
}

extension MainView {
    private var adoptable: [AppReport] { found(model.adoptable) }

    private var brewList: some View {
        List {
            let outdated = brew.filter(\.isOutdated)
            Section("Updates") {
                if outdated.isEmpty {
                    Label(t("Alle Pakete sind aktuell", "All packages are up to date"), systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                ForEach(outdated) { BrewRow(item: $0) }
            }
            if !adoptable.isEmpty {
                Section {
                    ForEach(adoptable) { AppRow(report: $0, offersAdoption: true) }
                    Text(t("Diese Apps gibt es in derselben Version bei Homebrew, und sie aktualisieren sich nicht selbst. Nach der Übergabe lassen sie sich hier per Knopf aktualisieren.", "Homebrew offers these apps in the same version, and they do not update themselves. After the handover, you can upgrade them here with a button."))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } header: {
                    Text(t("Übergabe an Homebrew möglich (\(adoptable.count))", "Can be handed over to Homebrew (\(adoptable.count))"))
                }
            }
            ForEach([true, false], id: \.self) { isCask in
                let items = brew.filter { $0.isCask == isCask && !$0.isOutdated }
                if !items.isEmpty {
                    Section(isCask ? "Casks (\(items.count))" : t("Formeln (\(items.count))", "Formulae (\(items.count))")) {
                        ForEach(items) { item in
                            LabeledContent(item.name) { Text(item.installed.split(separator: ",").first.map(String.init) ?? "").monospacedDigit() }
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }
}

struct AppRow: View {
    @Environment(AppModel.self) private var model
    let report: AppReport
    var offersAdoption = false
    @State private var expanded = false
    @State private var asksToAdopt = false

    // Meldungen und Einzelheiten sind eigene Zeilen. In kurzen Listen passt macOS die Höhe einer vorhandenen Zeile nicht an.
    var body: some View {
        header.listRowSeparator(failures.isEmpty && !showsDetails ? .automatic : .hidden, edges: .bottom)
            .task(id: showsDetails ? model.notesKey(report) : nil) { if showsDetails, ReleaseNotes.isAvailable(for: report) { await model.loadNotes(report) } }
        ForEach(failures, id: \.self) { text in
            FailureText(text: text).extraRow(showsSeparator: text == failures.last && !showsDetails)
        }
        if showsDetails {
            if ReleaseNotes.isAvailable(for: report) { NotesView(report: report).extraRow(showsSeparator: false).id(model.isLoadingNotes(report)) }
            SourceList(report: report).extraRow(showsSeparator: true)
        }
    }

    private var showsDetails: Bool { expanded && !model.isExcluded(report) }

    private var failures: [LocalText] {
        [model.cask(for: report).flatMap { model.upgrades[$0.id] }, model.isSelf(report) ? model.selfUpdate : nil,
         model.appUpdates[report.id], model.adoptions[report.id]].compactMap { if case .failed(let text) = $0 { text } else { nil } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button { expanded.toggle() } label: {
                Image(systemName: "chevron.right").rotationEffect(.degrees(expanded ? 90 : 0)).frame(width: 14)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(expanded ? t("Einzelheiten ausblenden", "Hide details") : t("Einzelheiten anzeigen", "Show details"))
            Image(nsImage: NSWorkspace.shared.icon(forFile: report.app.path)).resizable().frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(report.app.name).fontWeight(.medium)
                HStack(spacing: 14) {
                    versionLine.foregroundStyle(.secondary)
                    if !model.isExcluded(report), !offersAdoption { hint }
                }
                .font(.callout)
            }
            Spacer(minLength: 24)
            if report.status == .possible, !model.isIgnored(report), !model.isExcluded(report) {
                Button(t("Version überspringen", "Skip Version")) { model.toggleIgnore(report) }
                    .help(t("Ausblenden, bis eine andere Version gemeldet wird", "Hide until a different version is reported"))
            }
            if report.status == .uncheckable || report.status == .failed, !model.isExcluded(report) {
                Menu(t("Melden", "Report")) { SubmissionButtons(report: report) }
                    .fixedSize()
                    .help(t("App melden, damit sie künftig geprüft werden kann", "Report the app so that it can be checked in future"))
            }
            if model.adoptions[report.id] == .running {
                ProgressView().controlSize(.small)
                Text(t("Wird übergeben", "Handing over")).foregroundStyle(.secondary)
            } else if offersAdoption {
                Button(t("Übergeben …", "Hand Over …")) { asksToAdopt = true }
            } else if let cask = model.cask(for: report) {
                UpgradeButton(item: cask)
            } else if model.isUpgraded(report) {
                UpgradedLabel()
            } else if model.appUpdates[report.id] == .waiting {
                Text(t("Wartet", "Waiting")).foregroundStyle(.secondary)
            } else if model.appUpdates[report.id] == .running {
                ProgressView().controlSize(.small)
                Text(t("Wird aktualisiert", "Updating")).foregroundStyle(.secondary)
            } else if model.canUpdate(report) {
                Button(t("Aktualisieren", "Update")) { Task { await model.update(report) } }
                    .help(t("\(report.app.name) direkt in Appmeister aktualisieren. Geprüft wird die Signatur des Herstellers.", "Update \(report.app.name) right here in Appmeister. The vendor’s signature is verified."))
            } else if model.isSelf(report) {
                if report.decisive?.isNewer == true { SelfUpdateButton(report: report) }
            } else {
                Button(report.decisive?.source == .appStore ? "App Store" : t("Öffnen", "Open")) { model.open(report) }
                    .help(report.decisive?.source == .appStore ? t("Im App Store zeigen", "Show in the App Store") : t("App starten und dort aktualisieren", "Launch the app and update it there"))
            }
            // Als Text gesetzt hat das Symbol die Zeilenhöhe der anderen Knöpfe, als Bild wäre der Knopf niedriger.
            Menu { actions } label: { Text(Image(systemName: "ellipsis")) }
                .menuIndicator(.hidden).fixedSize().accessibilityLabel(t("Weitere Aktionen", "More actions"))
        }
        .padding(.vertical, 3)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 66 }   // sonst beginnt die Linie bei „Aktualisiert“
        .contextMenu { actions }
        .confirmationDialog(t("\(report.app.name) an Homebrew übergeben?", "Hand \(report.app.name) over to Homebrew?"), isPresented: $asksToAdopt) {
            Button(t("Übergeben", "Hand Over")) { Task { await model.adopt(report) } }
            Button(t("Abbrechen", "Cancel"), role: .cancel) {}
        } message: {
            Text(t("Homebrew lädt die App einmal herunter und vergleicht die Versionen. Deine App und ihre Daten bleiben erhalten. Danach lässt sie sich hier per Knopf aktualisieren.",
                   "Homebrew downloads the app once and compares the versions. Your app and its data are kept. After that, you can upgrade it here with a button."))
        }
    }

    @ViewBuilder private var actions: some View {
        Button(t("App öffnen", "Open App")) { NSWorkspace.shared.open(URL(filePath: report.app.path)) }
        if let cask = model.cask(for: report) { Button(t("Befehl kopieren", "Copy Command")) { cask.copyCommand() } }
        if let cask = report.adoptableCask, model.adoptions[report.id] != .running {
            Button(t("An Homebrew übergeben …", "Hand Over to Homebrew …")) { asksToAdopt = true }
            if model.adoptions[report.id] != nil { Button(t("Befehl kopieren", "Copy Command")) { copy("brew install --cask --adopt \(cask)") } }
        }
        if model.website(report) != nil { Button(t("Webseite öffnen", "Open Website")) { model.openWebsite(report) } }
        Button(t("Im Finder zeigen", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: report.app.path)]) }
        if report.status != .system {
            Divider()
            if [.update, .possible].contains(report.status), !model.isExcluded(report) {
                Button(model.isIgnored(report) ? t("Version \(report.headline?.latest ?? "") nicht mehr überspringen", "Stop Skipping Version \(report.headline?.latest ?? "")") : t("Version \(report.headline?.latest ?? "") überspringen", "Skip Version \(report.headline?.latest ?? "")")) {
                    model.toggleIgnore(report)
                }
            }
            Button(model.isExcluded(report) ? t("Wieder prüfen", "Check Again") : t("Nicht prüfen, solange \(report.app.version ?? "diese Version") installiert ist", "Don\'t Check While \(report.app.version ?? "This Version") Is Installed")) {
                model.toggleExclude(report)
            }
        }
    }

    /// Bei aktuellen Apps genügt die Version, die Quelle steht in den Einzelheiten.
    @ViewBuilder private var hint: some View {
        if let doubt = report.doubt {
            Text(t("Bitte gelegentlich in der App nachsehen", "Please check in the app from time to time")).foregroundStyle(.orange).lineLimit(1).help(t(doubt))
        } else if let finding = report.headline, report.status != .current {
            SourceLabel(finding: finding)
        }
    }

    private var versionLine: Text {
        var installed = report.app.version ?? t("unbekannt", "unknown")
        if let build = report.app.build, report.headline?.latest?.hasPrefix("\(installed) (") == true { installed += " (\(build))" }
        if model.isExcluded(report) { return Text(t("\(installed), wird in dieser Version nicht geprüft", "\(installed), not checked in this version")) }
        switch report.status {
        case .update: return Text(t("\(installed) → \(report.decisive?.latest ?? "neuer")", "\(installed) → \(report.decisive?.latest ?? "newer")"))
        case .possible where report.headline?.isSuccessor == true:
            return Text(t("\(installed), Nachfolger \(report.headline?.latest ?? "") als eigene App verfügbar", "\(installed), successor \(report.headline?.latest ?? "") available as a separate app"))
        case .possible where model.isUpdate(report): return Text(t("\(installed) → \(report.decisive?.latest ?? "neuer")", "\(installed) → \(report.decisive?.latest ?? "newer")"))
        case .possible: return Text(t("\(installed), gemeldet: \(report.decisive?.latest ?? "neuere Version")", "\(installed), reported: \(report.decisive?.latest ?? "newer version")"))
        case .current: return Text(installed)
        case .system: return Text(t("\(installed), wird mit macOS aktualisiert", "\(installed), updated with macOS"))
        case .uncheckable: return Text(t("\(installed), keine Update-Quelle bekannt", "\(installed), no update source known"))
        case .failed: return Text(t("\(installed), Abfrage fehlgeschlagen", "\(installed), check failed"))
        }
    }
}

/// Übertragen wird erst etwas, wenn man das Formular oder die Mail selbst abschickt.
struct SubmissionButtons: View {
    let report: AppReport

    var body: some View {
        let submission = Submission(report, appVersion: appVersion, system: systemVersion)
        Button(t("Über GitHub (Konto nötig)", "On GitHub (account needed)")) { NSWorkspace.shared.open(submission.github) }
        Button(t("Per Mail", "By Email")) { NSWorkspace.shared.open(submission.mail(Localization.shared.language)) }
    }
}

private var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
private var systemVersion: String { ProcessInfo.processInfo.operatingSystemVersionString.replacing("Version ", with: "") }

/// Fehler in Appmeister selbst, im Hilfe-Menü
struct BugReportMenu: View {
    var body: some View {
        Menu(t("Fehler melden", "Report a Bug")) {
            Link(t("Über GitHub (Konto nötig)", "On GitHub (account needed)"), destination: Submission.bugOnGitHub(appVersion: appVersion, system: systemVersion))
            Link(t("Per Mail", "By Email"), destination: Submission.bugByMail(Localization.shared.language, appVersion: appVersion, system: systemVersion))
        }
    }
}

/// Schlichter Text ohne Hintergrund, damit die Angabe nicht wie ein Button aussieht
struct SourceLabel: View {
    let finding: Finding
    var body: some View {
        Text(t("Quelle: ", "Source: ") + t(finding.source.label) + (finding.confidence == .high ? "" : ", " + t(finding.confidence.label))
            + (finding.channel == nil ? "" : t(", Vorabversion", ", pre-release")))
            .foregroundStyle(.secondary).lineLimit(1).help(explanation)
    }

    private var explanation: String {
        switch (finding.source, finding.confidence) {
        case (_, .high): t("Die Angabe stammt direkt aus der Update-Quelle der App.", "This information comes directly from the app’s update source.")
        case (.caskCatalog, .medium): t("Die Kennung der App steht auch im Homebrew-Katalog.", "The app’s identifier is also listed in the Homebrew catalog.")
        case (.caskCatalog, .low): t("Im Homebrew-Katalog passt nur der Name. Bitte in der App selbst nachsehen, ob es die Version gibt.", "Only the name matches in the Homebrew catalog. Please check in the app itself whether this version exists.")
        default: t("Bitte in der App selbst nachsehen, ob es die Version gibt.", "Please check in the app itself whether this version exists.")
        }
    }
}

/// Der Text wird erst beim Aufklappen geladen.
struct NotesView: View {
    @Environment(AppModel.self) private var model
    let report: AppReport

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t("Was ist neu?", "What’s new?")).fontWeight(.medium)
            switch model.notes[model.notesKey(report)] {
            case nil, .loading:
                ProgressView().controlSize(.small)
            case .loaded(let notes):
                if notes.text.isEmpty, let link = notes.link {
                    Link(t("Angaben auf der Webseite öffnen", "Open details on the website"), destination: link)
                } else {
                    Text(verbatim: notes.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                if notes.isTruncated, let link = notes.link {
                    Link(t("Vollständigen Text öffnen", "Open full text"), destination: link)
                } else if notes.isTruncated {
                    Text(verbatim: "…")
                }
            case .some(.none):
                Text(t("Der Hersteller macht dazu keine Angaben.", "The vendor provides no details.")).foregroundStyle(.secondary)
            case .failed:
                Text(t("Die Angaben waren nicht abrufbar.", "The details could not be retrieved.")).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .frame(maxWidth: 640, alignment: .leading)
    }
}

struct SourceList: View {
    let report: AppReport
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if report.findings.isEmpty { Text(t("Keine Quelle gefunden. Bitte in der App selbst nachsehen.", "No source found. Please check in the app itself.")) }
            ForEach(report.findings, id: \.self) { finding in
                HStack(alignment: .firstTextBaseline) {
                    Text(t(finding.source.label)).frame(width: 120, alignment: .leading)
                    if let error = finding.error {
                        Text(t(error)).foregroundStyle(.orange)
                    } else {
                        Text("\(finding.latest ?? t("unbekannt", "unknown")) (\(t(finding.confidence.label)))\(finding.note.map { ". " + t($0) } ?? "")")
                    }
                }
            }
        }
        .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
    }
}

struct UpgradeButton: View {
    @Environment(AppModel.self) private var model
    let item: BrewItem

    var body: some View {
        // Homebrew beendet die App vor dem Tausch. Für Appmeister selbst muss der Befehl deshalb im Terminal laufen.
        if item.isSelf {
            Button(t("Befehl kopieren", "Copy Command")) { item.copyCommand() }
                .help(t("Bitte im Terminal ausführen: \(item.command)", "Please run in Terminal: \(item.command)"))
        } else { upgrade }
    }

    @ViewBuilder private var upgrade: some View {
        switch model.upgrades[item.id] {
        case .waiting: Text(t("Wartet", "Waiting")).foregroundStyle(.secondary)
        case .running:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(t("Wird aktualisiert", "Upgrading")).foregroundStyle(.secondary)
            }
        case .done: UpgradedLabel()
        case .failed, nil:
            Button(t("Aktualisieren", "Upgrade")) { model.upgrade([item]) }
                .help(t("\(item.name) direkt in Appmeister aktualisieren, ohne Terminal", "Upgrade \(item.name) right here in Appmeister, without Terminal"))
        }
    }
}

private struct UpgradedLabel: View {
    var body: some View {
        Label(t("Aktualisiert", "Upgraded"), systemImage: "checkmark").foregroundStyle(.secondary)
    }
}

struct SelfUpdateButton: View {
    @Environment(AppModel.self) private var model
    let report: AppReport

    var body: some View {
        if model.selfUpdate == .running {
            ProgressView().controlSize(.small)
            Text(t("Wird aktualisiert", "Updating")).foregroundStyle(.secondary)
        } else if report.app.path == Bundle.main.bundlePath {
            Button(t("Aktualisieren", "Update")) { Task { await model.updateSelf() } }
                .help(t("Neue Version laden, Signatur prüfen und Appmeister neu starten", "Download the new version, verify its signature and restart Appmeister"))
        } else {   // eine zweite Kopie, nicht die laufende App
            Button(t("Herunterladen", "Download")) { model.openWebsite(report) }.help(t("Seite mit der neuen Version auf GitHub öffnen", "Open the page with the new version on GitHub"))
        }
    }
}

private extension View {
    /// Zeile unter einer App oder einem Paket, eingerückt bis zum Namen
    func extraRow(showsSeparator: Bool, indent: CGFloat = 66) -> some View {
        frame(maxWidth: .infinity, alignment: .leading).padding(.leading, indent).padding(.bottom, 3)
            .alignmentGuide(.listRowSeparatorLeading) { _ in indent }
            .listRowSeparator(.hidden, edges: .top).listRowSeparator(showsSeparator ? .automatic : .hidden, edges: .bottom)
    }
}

struct FailureText: View {
    let text: LocalText
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t(text)).font(.callout).foregroundStyle(.orange).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if text == Homebrew.notAllowed || text == SparkleUpdate.notAllowed {
                Button(t("App-Verwaltung öffnen", "Open App Management")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles")!)
                }
            }
        }
    }
}

private func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

extension BrewItem {
    var isSelf: Bool { isCask && token == "appmeister" }
    var command: String { "brew upgrade " + (isCask ? "--cask " : "") + name }

    func copyCommand() { copy(command) }
}

struct BrewRow: View {
    let item: BrewItem

    @Environment(AppModel.self) private var model

    private var failure: LocalText? { if case .failed(let text) = model.upgrades[item.id] { text } else { nil } }

    var body: some View {
        header.listRowSeparator(failure == nil ? .automatic : .hidden, edges: .bottom)
        if let failure { FailureText(text: failure).extraRow(showsSeparator: true, indent: 42).id(failure) }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "mug").frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).fontWeight(.medium)
                Text("\(item.installed) → \(item.latest)\(item.pinned ? t(", angeheftet", ", pinned") : "")").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Text(item.isCask ? "Cask" : t("Formel", "Formula")).font(.caption).foregroundStyle(.secondary)
            // Der Text gibt die Höhe der anderen Knöpfe vor, das Symbol allein wäre höher.
            Button { item.copyCommand() } label: { Text(verbatim: "M").hidden().overlay { Image(systemName: "doc.on.doc").imageScale(.small) } }
                .help(t("Befehl kopieren, um im Terminal selbst zu aktualisieren:\n\(item.command)", "Copy the command to upgrade in Terminal yourself:\n\(item.command)"))
                .accessibilityLabel(t("Befehl kopieren", "Copy Command"))
            if !item.pinned { UpgradeButton(item: item) }
        }
        .padding(.vertical, 3)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 42 }
    }
}

/// Ab macOS 26 liegen benachbarte Knöpfe auf einer gemeinsamen Fläche und sehen aus wie einer. Abstände trennen sie.
private struct MainToolbar: ViewModifier {
    @Environment(AppModel.self) private var model

    // Gehört an die Detailansicht. An der ganzen `NavigationSplitView` bleiben die Abstände wirkungslos.
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.toolbar {
                if model.hasStoreUpdates {
                    ToolbarItem(placement: .primaryAction) { storeButton }
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                }
                ToolbarItem(placement: .primaryAction) { installButton }
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ToolbarItem(placement: .primaryAction) { scanButton }
            }
        } else {
            content.toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if model.hasStoreUpdates { storeButton }
                    installButton
                    scanButton
                }
            }
        }
    }

    private var storeButton: some View {
        Button(t("App-Store-Updates", "App Store Updates"), systemImage: "bag") { model.openStoreUpdates() }
            .labelStyle(.titleAndIcon)
            .help(t("Update-Seite im App Store öffnen", "Open the updates page in the App Store"))
    }

    private var installButton: some View {
        let count = model.installableCount
        let title = switch count {
        case 0: t("Updates installieren", "Install Updates")
        case 1: t("1 Update installieren", "Install 1 Update")
        default: t("\(count) Updates installieren", "Install \(count) Updates")
        }
        return Button(title, systemImage: "arrow.down.circle") { Task { await model.installAll() } }
            .labelStyle(.titleAndIcon).disabled(count == 0 || model.isInstallingAll || model.isUpgrading)
            .help(t("Alle Updates mit dem Knopf „Aktualisieren“ nacheinander installieren. Laufende Apps werden übersprungen.",
                    "Install all updates that have an “Update” button, one after another. Running apps are skipped."))
    }

    @ViewBuilder private var scanButton: some View {
        if model.isScanning {
            ProgressView(value: model.progress).frame(width: 90).padding(.horizontal, 6)
        } else {
            Button(t("Scannen", "Scan"), systemImage: "arrow.clockwise") { model.startScan() }
                .help(t("Alle Quellen abfragen", "Check all sources"))
        }
    }
}
