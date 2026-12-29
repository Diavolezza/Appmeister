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
                Label(item.title, systemImage: item.symbol).badge(model.count(item))
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                if let failure = model.lastFailure {
                    Label("Der Scan um \(failure.formatted(date: .omitted, time: .shortened)) Uhr ist fehlgeschlagen, vermutlich ohne Internet. Angezeigt wird das vorige Ergebnis.", systemImage: "wifi.exclamationmark")
                        .font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8).background(.yellow.opacity(0.2))
                }
                ForEach(model.result?.warnings ?? [], id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8).background(.yellow.opacity(0.2))
                }
                content
            }
            .navigationTitle((filter ?? .updates).title)
            .navigationSubtitle(subtitle)
        }
        .onChange(of: model.visibleFilters) { _, visible in
            if let filter, !visible.contains(filter) { self.filter = .updates }
        }
        .searchable(text: $search, prompt: filter == .homebrew ? "Paket suchen" : "App suchen")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if model.isScanning {
                    ProgressView(value: model.progress).frame(width: 90).padding(.horizontal, 6)
                } else {
                    Button("Scannen", systemImage: "arrow.clockwise") { model.startScan() }
                        .help("Alle Quellen abfragen")
                }
            }
        }
    }

    private var subtitle: String {
        if model.isScanning { return "Scan läuft" }
        guard let date = model.result?.date else { return "" }
        return "Letzter Scan: " + date.formatted(date: .abbreviated, time: .shortened)
    }

    @ViewBuilder private var content: some View {
        if reports.isEmpty && brew.isEmpty && possible.isEmpty {
            if model.result == nil {
                ContentUnavailableView("Der erste Scan läuft", systemImage: "arrow.clockwise")
            } else if !search.isEmpty {
                ContentUnavailableView.search(text: search)
            } else {
                ContentUnavailableView(filter == .updates ? "Keine Updates gefunden" : "Keine Einträge",
                                       systemImage: filter == .updates ? "checkmark.circle" : "tray")
            }
        } else if filter == .homebrew {
            brewList
        } else {
            List {
                if !reports.isEmpty {
                    Section { ForEach(reports) { AppRow(report: $0) } }
                } else if filter == .updates, brew.isEmpty, search.isEmpty {
                    Label("Keine sicheren Updates gefunden", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                if !brew.isEmpty {
                    Section("Homebrew-Pakete") { ForEach(brew) { BrewRow(item: $0) } }
                }
                if !possible.isEmpty {
                    Section {
                        ForEach(possible) { AppRow(report: $0) }
                        Text("Bitte in der App selbst nach Updates suchen. Bietet sie nichts an, hilft „Version überspringen“. Diese Apps zählen erst nach sieben Tagen als Update.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } header: {
                        Text("Möglicherweise neuer")
                    }
                }
            }
        }
    }
}

extension MainView {
    private var brewList: some View {
        List {
            let outdated = brew.filter(\.isOutdated)
            Section("Updates") {
                if outdated.isEmpty {
                    Label("Alle Pakete sind aktuell", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                ForEach(outdated) { BrewRow(item: $0) }
            }
            ForEach([true, false], id: \.self) { isCask in
                let items = brew.filter { $0.isCask == isCask && !$0.isOutdated }
                if !items.isEmpty {
                    Section(isCask ? "Casks (\(items.count))" : "Formeln (\(items.count))") {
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
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button { expanded.toggle() } label: {
                    Image(systemName: "chevron.right").rotationEffect(.degrees(expanded ? 90 : 0)).frame(width: 14)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(expanded ? "Quellen ausblenden" : "Quellen anzeigen")
                Image(nsImage: NSWorkspace.shared.icon(forFile: report.app.path)).resizable().frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(report.app.name).fontWeight(.medium)
                    HStack(spacing: 14) {
                        versionLine.foregroundStyle(.secondary)
                        if let finding = report.headline, !model.isExcluded(report) { SourceLabel(finding: finding) }
                    }
                    .font(.callout)
                }
                Spacer(minLength: 24)
                if report.status == .possible, !model.isIgnored(report), !model.isExcluded(report) {
                    Button("Version überspringen") { model.toggleIgnore(report) }
                        .help("Ausblenden, bis eine andere Version gemeldet wird")
                }
                Button(report.decisive?.source == .appStore ? "App Store" : "Öffnen") { model.open(report) }
                    .help(report.decisive?.source == .appStore ? "Im App Store zeigen" : "App starten und dort aktualisieren")
                Menu { actions } label: { Image(systemName: "ellipsis") }
                    .menuIndicator(.hidden).fixedSize().accessibilityLabel("Weitere Aktionen")
            }
            if expanded, !model.isExcluded(report) { SourceList(report: report).padding(.leading, 66) }
        }
        .padding(.vertical, 3)
        .contextMenu { actions }
    }

    @ViewBuilder private var actions: some View {
        Button("App öffnen") { NSWorkspace.shared.open(URL(filePath: report.app.path)) }
        if model.website(report) != nil { Button("Webseite öffnen") { model.openWebsite(report) } }
        Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: report.app.path)]) }
        if report.status != .system {
            Divider()
            if [.update, .possible].contains(report.status), !model.isExcluded(report) {
                Button(model.isIgnored(report) ? "Version \(report.headline?.latest ?? "") nicht mehr überspringen" : "Version \(report.headline?.latest ?? "") überspringen") {
                    model.toggleIgnore(report)
                }
            }
            Button(model.isExcluded(report) ? "Wieder prüfen" : "Nicht prüfen, solange \(report.app.version ?? "diese Version") installiert ist") {
                model.toggleExclude(report)
            }
        }
    }

    private var versionLine: Text {
        let installed = report.app.version ?? "unbekannt"
        if model.isExcluded(report) { return Text("\(installed), wird in dieser Version nicht geprüft") }
        switch report.status {
        case .update: return Text("\(installed) → \(report.decisive?.latest ?? "neuer")")
        case .possible where report.headline?.isSuccessor == true:
            return Text("\(installed), Nachfolger \(report.headline?.latest ?? "") als eigene App verfügbar")
        case .possible where model.isUpdate(report): return Text("\(installed) → \(report.decisive?.latest ?? "neuer")")
        case .possible: return Text("\(installed), gemeldet: \(report.decisive?.latest ?? "neuere Version")")
        case .current: return Text(installed)
        case .system: return Text("\(installed), wird mit macOS aktualisiert")
        case .uncheckable: return Text("\(installed), keine Update-Quelle bekannt")
        case .failed: return Text("\(installed), Abfrage fehlgeschlagen")
        }
    }
}

/// Schlichter Text ohne Hintergrund, damit die Angabe nicht wie ein Button aussieht
struct SourceLabel: View {
    let finding: Finding
    var body: some View {
        Text("Quelle: " + finding.source.label + (finding.confidence == .high ? "" : ", " + finding.confidence.label))
            .foregroundStyle(.secondary).lineLimit(1)
    }
}

struct SourceList: View {
    let report: AppReport
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if report.findings.isEmpty { Text("Keine Quelle gefunden. Bitte in der App selbst nachsehen.") }
            ForEach(report.findings, id: \.self) { finding in
                HStack(alignment: .firstTextBaseline) {
                    Text(finding.source.label).frame(width: 120, alignment: .leading)
                    if let error = finding.error {
                        Text(error).foregroundStyle(.orange)
                    } else {
                        Text("\(finding.latest ?? "unbekannt") (\(finding.confidence.label))\(finding.note.map { ". " + $0 } ?? "")")
                    }
                }
            }
        }
        .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
    }
}

struct BrewRow: View {
    let item: BrewItem
    private var command: String { "brew upgrade " + (item.isCask ? "--cask " : "") + item.name }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "mug").frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).fontWeight(.medium)
                Text("\(item.installed) → \(item.latest)\(item.pinned ? ", angeheftet" : "")").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Text(item.isCask ? "Cask" : "Formel").font(.caption).foregroundStyle(.secondary)
            Button("Befehl kopieren", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
            }
            .labelStyle(.iconOnly).help(command)
        }
        .padding(.vertical, 3)
    }
}
