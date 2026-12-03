import SwiftUI
import Charts

struct KpiCard: View {
    let title: String
    let value: String
    let comparison: DashboardData.Comparison
    var tone: MoneyText.Tone = .plain
    var icon: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                Spacer()
                if let icon { Image(systemName: icon).font(.footnote).foregroundStyle(Theme.muted).accessibilityHidden(true) }
            }
            MoneyText(text: value, tone: tone)
                .font(.title3.weight(.semibold)).minimumScaleFactor(0.6).lineLimit(1)
            Text(comparison.text).font(.caption2)
                .foregroundStyle(comparison.tone == "positive" ? Theme.positive : comparison.tone == "negative" ? Theme.negative : Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// Cashflow: Einnahmen und Ausgaben, Netto oder Vermögensverlauf (Reiter wie in der Web-App).
struct CashflowChart: View {
    let buckets: [DashboardData.Bucket]
    let code: String
    @State private var mode = Mode.flows

    enum Mode: String, CaseIterable, Identifiable {
        case flows = "Ein-/Ausgaben", net = "Netto", balance = "Vermögen"
        var id: Self { self }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHeading(title: "Cashflow")
            Picker("Darstellung", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            if buckets.isEmpty {
                Text("Keine Daten im Zeitraum.").font(.footnote).foregroundStyle(Theme.muted)
            } else {
                chart.frame(height: 200)
            }
        }
        .card()
    }

    @ViewBuilder private var chart: some View {
        switch mode {
        case .flows:
            Chart {
                ForEach(buckets) { b in
                    BarMark(x: .value("Zeitraum", b.label), y: .value("Betrag", b.income))
                        .foregroundStyle(by: .value("Art", "Einnahmen")).position(by: .value("Art", "Einnahmen"))
                    BarMark(x: .value("Zeitraum", b.label), y: .value("Betrag", b.expense))
                        .foregroundStyle(by: .value("Art", "Ausgaben")).position(by: .value("Art", "Ausgaben"))
                }
            }
            .chartForegroundStyleScale(["Einnahmen": Theme.positive, "Ausgaben": Theme.accent])
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
        case .net:
            Chart(buckets) { b in
                BarMark(x: .value("Zeitraum", b.label), y: .value("Netto", b.net))
                    .foregroundStyle(b.net < 0 ? Theme.negative : Theme.accent)
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
        case .balance:
            Chart(buckets) { b in
                LineMark(x: .value("Zeitraum", b.label), y: .value("Vermögen", b.balance))
                    .foregroundStyle(Theme.accent).interpolationMethod(.monotone)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
        }
    }
}

/// Ausgaben nach Kategorie (Ringdiagramm mit der Farbfolge der Web-App).
struct CategoryChart: View {
    let categories: [DashboardData.CategoryShare]
    let code: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHeading(title: "Ausgaben", subtitle: "Nach Kategorie")
            if categories.isEmpty {
                Text("Keine Ausgaben im Zeitraum.").font(.footnote).foregroundStyle(Theme.muted)
            } else {
                Chart(Array(categories.enumerated()), id: \.element.id) { index, category in
                    SectorMark(angle: .value("Betrag", category.amount), innerRadius: .ratio(0.6), angularInset: 1.5)
                        .foregroundStyle(Theme.chartPalette[min(index, Theme.chartPalette.count - 1)])
                }
                .frame(height: 170)
                .accessibilityHidden(true)
                ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                    HStack {
                        Circle().fill(Theme.chartPalette[min(index, Theme.chartPalette.count - 1)]).frame(width: 10, height: 10)
                        Text(category.name).foregroundStyle(Theme.text)
                        Spacer()
                        MoneyText(text: Money.format(category.amount, code: code))
                        Text("\(Int(category.share.rounded())) %").foregroundStyle(Theme.muted).frame(minWidth: 44, alignment: .trailing)
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .card()
    }
}

struct BudgetCard: View {
    let budget: DashboardData.Budget?
    let code: String
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                PanelHeading(title: "Monatsbudget")
                Spacer()
                Button(budget == nil ? "Festlegen" : "Ändern", action: onEdit).font(.footnote.weight(.semibold))
            }
            if let budget {
                ProgressView(value: min(budget.progress, 100), total: 100)
                    .tint(budget.progress >= 100 ? Theme.negative : Theme.accent)
                HStack {
                    Text("\(Money.format(budget.spent, code: code)) von \(Money.format(budget.amount, code: code))")
                    Spacer()
                    MoneyText(text: Money.format(budget.remaining, code: code), tone: budget.remaining < 0 ? .negative : .muted)
                }
                .font(.footnote).foregroundStyle(Theme.muted)
                .accessibilityElement(children: .combine)
            } else {
                Text("Noch kein Monatsbudget festgelegt.").font(.footnote).foregroundStyle(Theme.muted)
            }
        }
        .card()
    }
}
