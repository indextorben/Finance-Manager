import SwiftUI

/// Finanzübersicht wie in der Web-App: Vermögen, Kennzahlen, Diagramme, Prognose, Konten.
struct DashboardView: View {
    @Environment(AppModel.self) private var app
    @State private var model = DashboardModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.gap) {
                    if let error = model.error {
                        Label(error, systemImage: "wifi.exclamationmark")
                            .foregroundStyle(Theme.muted).card()
                    }
                    if let data = model.data {
                        DashboardContent(data: data)
                    } else if model.isLoading {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                    } else if model.error == nil {
                        ContentUnavailableView("Noch keine Daten", systemImage: "chart.bar")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .themedScreen()
            .refreshable { await model.load(using: app.apiClient) }
            .task { await model.load(using: app.apiClient) }
            .navigationTitle("Übersicht")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("Zeitraum", selection: $model.period) {
                        ForEach(DashboardModel.periodKeys, id: \.self) { key in
                            Text(model.data?.periods[key] ?? key).tag(key)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
            .onChange(of: model.period) { Task { await model.load(using: app.apiClient) } }
        }
    }
}

private struct DashboardContent: View {
    let data: DashboardData
    private var code: String { data.currencyCode }
    private func money(_ value: Double) -> String { Money.format(value, code: code) }

    var body: some View {
        netWorth
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.gap), GridItem(.flexible())], spacing: Theme.gap) {
            KpiCard(title: "Einnahmen", value: money(data.totals.income), comparison: data.comparisons.income)
            KpiCard(title: "Ausgaben", value: money(data.totals.expense), comparison: data.comparisons.expense)
            KpiCard(title: "Cashflow", value: money(data.cashflow), comparison: data.comparisons.cashflow,
                    tone: data.cashflow < 0 ? .negative : .positive)
            KpiCard(title: "Sparquote",
                    value: data.savingsRate.map { ($0 / 100).formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))) } ?? "–",
                    comparison: data.comparisons.savings)
        }
        CashflowChart(buckets: data.series.current, code: code)
        CategoryChart(categories: data.categories, code: code)
        if let budget = data.monthlyBudget { BudgetCard(budget: budget, code: code) }
        if data.forecast.available { forecast }
        if !data.upcoming.isEmpty { upcoming }
        if !data.insights.isEmpty { insights }
        if !data.recent.isEmpty { recent }
        if !data.accounts.isEmpty { accounts }
    }

    private var netWorth: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("VERMÖGEN").font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(Theme.muted)
            MoneyText(text: money(data.balance), tone: .plain)
                .font(.largeTitle.weight(.semibold)).minimumScaleFactor(0.6).lineLimit(1)
            HStack(spacing: 4) {
                MoneyText(text: money(data.wealthChange), tone: data.wealthChange < 0 ? .negative : .positive)
                if let percent = data.wealthPercent {
                    Text("(\((percent / 100).formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE")))))")
                        .foregroundStyle(Theme.muted)
                }
                Text("im Zeitraum").foregroundStyle(Theme.muted)
            }
            .font(.footnote.weight(.semibold))
            Text(data.period.label).font(.caption).foregroundStyle(Theme.muted)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private var forecast: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeading(title: "Prognose Monatsende", subtitle: Day.display(data.forecast.end))
            row("Erwartete Einnahmen", data.forecast.income, .positive)
            row("Erwartete Ausgaben", data.forecast.expense, .negative)
            Divider().overlay(Theme.border)
            row("Voraussichtlicher Stand", data.forecast.balance, .plain)
        }.card()
    }

    private func row(_ title: String, _ value: Double, _ tone: MoneyText.Tone) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.muted)
            Spacer()
            MoneyText(text: money(value), tone: tone)
        }.font(.subheadline).accessibilityElement(children: .combine)
    }

    private var upcoming: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeading(title: "Kommende Zahlungen")
            ForEach(data.upcoming.prefix(8)) { payment in
                HStack {
                    VStack(alignment: .leading) {
                        Text(payment.description).foregroundStyle(Theme.text)
                        Text(Day.display(payment.date)).font(.caption).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    MoneyText(text: money(payment.amount))
                }.accessibilityElement(children: .combine)
            }
        }.card()
    }

    private var insights: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeading(title: "Finanzielle Insights")
            ForEach(data.insights) { insight in
                Label(insight.text, systemImage: "lightbulb").font(.subheadline).foregroundStyle(Theme.text)
            }
        }.card()
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeading(title: "Letzte Transaktionen")
            ForEach(data.recent) { item in
                HStack {
                    VStack(alignment: .leading) {
                        Text(item.description).foregroundStyle(Theme.text)
                        Text([Day.display(item.date), item.category].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    MoneyText(text: (item.type == .income ? "+" : "−") + money(item.grossAmount),
                              tone: item.type == .income ? .positive : .plain)
                }.accessibilityElement(children: .combine)
            }
        }.card()
    }

    private var accounts: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeading(title: "Konten")
            ForEach(data.accounts) { account in
                HStack {
                    Text(account.name).foregroundStyle(Theme.text)
                    Spacer()
                    MoneyText(text: money(account.balance), tone: account.balance < 0 ? .negative : .plain)
                }.accessibilityElement(children: .combine)
            }
        }.card()
    }
}
