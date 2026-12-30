import Charts
import SwiftUI
import UpdateCore

struct StatisticsView: View {
    let history: UpdateHistory
    @State private var period = Period.month
    @State private var selected: String?

    enum Period: CaseIterable, Identifiable {
        case week, month, year
        var id: Self { self }
        var unit: Calendar.Component {
            switch self {
            case .week: .weekOfYear
            case .month: .month
            case .year: .year
            }
        }
        var bars: Int { self == .year ? 5 : 12 }
        @MainActor var title: String {
            switch self {
            case .week: t("Wochen", "Weeks")
            case .month: t("Monate", "Months")
            case .year: t("Jahre", "Years")
            }
        }
        @MainActor func label(_ date: Date) -> String {
            let style = Date.FormatStyle(locale: Localization.shared.locale)
            return switch self {
            case .week: t("KW ", "W") + String(Calendar.current.component(.weekOfYear, from: date))
            case .month: date.formatted(style.month(.abbreviated))
            case .year: date.formatted(style.year())
            }
        }
    }

    private struct Bar: Identifiable {
        let label: String
        let count: UpdateHistory.Count
        var id: String { label }
    }

    var body: some View {
        // „Diese Woche“ soll auch bei offenem Fenster nach Mitternacht stimmen.
        TimelineView(.periodic(from: Calendar.current.startOfDay(for: .now), by: 3600)) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    table(context.date)
                    chart(context.date)
                    Text(t("Gezählt wird seit dem \(day(history.since)). Updates aus dem App Store und aus den Apps selbst zählen mit.",
                           "Counting since \(day(history.since)). Updates from the App Store and from the apps themselves are included."))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(24)
            }
        }
    }

    private func table(_ now: Date) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 32, verticalSpacing: 10) {
            GridRow {
                Text(t("Aktualisiert", "Updated")).gridColumnAlignment(.leading)
                Text("Apps")
                Text("Homebrew")
                Text(t("Summe", "Total"))
            }
            .foregroundStyle(.secondary)
            Divider()
            row(t("Diese Woche", "This week"), history.count(.weekOfYear, of: now))
            row(t("Dieser Monat", "This month"), history.count(.month, of: now))
            row(t("Dieses Jahr", "This year"), history.count(.year, of: now))
            Divider()
            row(t("Insgesamt", "All time"), history.total).fontWeight(.semibold)
        }
        .font(.title3)
        .textSelection(.enabled)
    }

    private func row(_ title: String, _ count: UpdateHistory.Count) -> some View {
        GridRow {
            Text(title)
            Text("\(count.apps)")
            Text("\(count.brew)")
            Text("\(count.total)")
        }
        .monospacedDigit()
    }

    private func chart(_ now: Date) -> some View {
        let bars = history.series(period.unit, last: period.bars, until: now).map { Bar(label: period.label($0.start), count: $0.count) }
        let homebrew = "Homebrew"
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(t("Verlauf", "History")).font(.headline)
                Spacer()
                Picker(t("Zeitraum", "Period"), selection: $period) {
                    ForEach(Period.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            Chart(bars) { bar in
                BarMark(x: .value(t("Zeitraum", "Period"), bar.label), y: .value(t("Anzahl", "Count"), bar.count.apps), width: .ratio(0.55))
                    .foregroundStyle(by: .value(t("Art", "Kind"), "Apps"))
                BarMark(x: .value(t("Zeitraum", "Period"), bar.label), y: .value(t("Anzahl", "Count"), bar.count.brew), width: .ratio(0.55))
                    .foregroundStyle(by: .value(t("Art", "Kind"), homebrew))
                if bar.label == selected {
                    RuleMark(x: .value(t("Zeitraum", "Period"), bar.label))
                        .foregroundStyle(.clear)
                        .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            Text("\(bar.label): \(bar.count.apps) Apps, \(bar.count.brew) Homebrew")
                                .font(.callout).padding(6).background(.regularMaterial, in: .rect(cornerRadius: 6))
                        }
                }
            }
            .chartForegroundStyleScale(domain: ["Apps", homebrew], range: [Color.chartApps, .chartBrew])
            .chartXScale(domain: bars.map(\.label))
            .chartYScale(domain: 0...max(4, (bars.map(\.count.total).max() ?? 0) * 6 / 5))
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
            .chartXSelection(value: $selected)
            .chartXAxis { AxisMarks { AxisValueLabel() } }
            .chartLegend(position: .bottom, alignment: .leading)
            .frame(height: 230)
        }
    }

    private func day(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: Localization.shared.locale))
    }
}

private extension Color {
    // Orange bleibt den offenen Updates vorbehalten.
    static let chartApps = adaptive(light: 0x257DE0, dark: 0x338CED)
    static let chartBrew = adaptive(light: 0x00B894, dark: 0x00A888)

    static func adaptive(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
