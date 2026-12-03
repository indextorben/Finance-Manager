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
                    PageHeader(eyebrow: model.data.map { _ in "Übersicht" }, title: "Finanzübersicht",
                               subtitle: model.data.map {
                                   "Dein Vermögen ist gegenüber dem Vergleichszeitraum um \(Money.format(abs($0.wealthChange), code: $0.currencyCode)) \($0.wealthChange < 0 ? "gesunken" : "gestiegen")."
                               })
                        .padding(.top, 4)
                    if model.data != nil { filterFields }
                    if let data = model.data {
                        DashboardContent(data: data) { await model.load(using: app.apiClient) }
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Filter", systemImage: "line.3.horizontal.decrease.circle") {
                        Picker("Zeitraum", selection: $model.filter.period) {
                            ForEach(DashboardModel.periodKeys, id: \.self) { key in
                                Text(model.data?.periods[key] ?? (key == "custom" ? "Benutzerdefiniert" : key)).tag(key)
                            }
                        }
                        Picker("Konto", selection: $model.filter.account) {
                            Text("Alle Konten").tag(String?.none)
                            ForEach(model.data?.accounts ?? []) { Text($0.name).tag(String?.some($0.id)) }
                        }
                        if (model.data?.currencies.count ?? 0) > 1 {
                            Picker("Währung", selection: $model.filter.currency) {
                                ForEach(model.data?.currencies ?? [], id: \.self) { Text($0).tag(String?.some($0)) }
                            }
                        }
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                if model.filter.period == "custom" {
                    HStack {
                        DatePicker("Von", selection: $model.filter.start, in: ...Date.now, displayedComponents: .date)
                        DatePicker("Bis", selection: $model.filter.end, in: ...Date.now, displayedComponents: .date)
                    }
                    .labelsHidden()
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Theme.background)
                }
            }
            .onChange(of: model.filter) { Task { await model.load(using: app.apiClient) } }
        }
    }
}

extension DashboardView {
    /// Zeitraum- und Konto-Auswahl direkt unter dem Seitenkopf, wie die Felder der Web-App.
    private var filterFields: some View {
        HStack(alignment: .top, spacing: 10) {
            field("Zeitraum") {
                Picker("Zeitraum", selection: $model.filter.period) {
                    ForEach(DashboardModel.periodKeys, id: \.self) { key in
                        Text(model.data?.periods[key] ?? (key == "custom" ? "Benutzerdefiniert" : key)).tag(key)
                    }
                }
            }
            field("Konto") {
                Picker("Konto", selection: $model.filter.account) {
                    Text("Alle Konten").tag(String?.none)
                    ForEach(model.data?.accounts ?? []) { Text($0.name).tag(String?.some($0.id)) }
                }
            }
        }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.footnote).foregroundStyle(Theme.muted)
            content()
                .pickerStyle(.menu)
                .tint(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius).stroke(Theme.border, lineWidth: 1))
        }
    }
}

private struct DashboardContent: View {
    @Environment(AppModel.self) private var app
    let data: DashboardData
    var onChanged: () async -> Void
    @State private var editBudget = false
    private var code: String { data.currencyCode }
    private func money(_ value: Double) -> String { Money.format(value, code: code) }

    var body: some View {
        // Zwei Gruppen, damit die Zahl der Kinder unter dem ViewBuilder-Limit (10) bleibt.
        Group { top }
        Group { bottom }
    }

    @ViewBuilder private var top: some View {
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
    }

    @ViewBuilder private var bottom: some View {
        BudgetCard(budget: data.monthlyBudget, code: code) { editBudget = true }
        if data.forecast.available { forecast }
        if !data.upcoming.isEmpty { upcoming }
        if !data.insights.isEmpty { insights }
        if !data.recent.isEmpty { recent }
        if !data.accounts.isEmpty { accounts }
    }

    private var budgetSheet: some View {
        BudgetFormView(current: data.monthlyBudget?.amount) { await onChanged() }
    }

    private var netWorth: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("GESAMTVERMÖGEN").font(.caption.weight(.semibold)).tracking(1.4).foregroundStyle(Theme.muted)
            MoneyText(text: money(data.balance), tone: .plain)
                .font(.system(size: 44, weight: .bold)).minimumScaleFactor(0.6).lineLimit(1)
            HStack(spacing: 4) {
                Image(systemName: data.wealthChange < 0 ? "arrow.down.right" : "arrow.up.right")
                MoneyText(text: money(data.wealthChange), tone: data.wealthChange < 0 ? .negative : .positive)
                if let percent = data.wealthPercent {
                    Text("(\((percent / 100).formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE")))))")
                        .foregroundStyle(Theme.muted)
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(data.wealthChange < 0 ? Theme.negative : Theme.positive)
            Text("gegenüber dem Vergleichszeitraum").font(.footnote).foregroundStyle(Theme.muted)
            Divider().overlay(Theme.border).padding(.top, 4)
            HStack {
                Text("Verfügbar nach Rücklage").foregroundStyle(Theme.muted)
                Spacer()
                MoneyText(text: money(data.available ?? data.balance), tone: .plain).fontWeight(.semibold)
            }
            .font(.subheadline)
            HStack {
                Text("Steuerrücklage · geschätzt").foregroundStyle(Theme.muted)
                Spacer()
                MoneyText(text: money(data.reserve ?? 0), tone: .plain).fontWeight(.semibold)
            }
            .font(.subheadline)
            Text("Inklusive Anfangssalden · \(data.period.label)").font(.caption).foregroundStyle(Theme.muted)
        }
        .card()
        .accessibilityElement(children: .combine)
        .sheet(isPresented: $editBudget) { budgetSheet }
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
