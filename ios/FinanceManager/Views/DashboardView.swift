import SwiftUI
import Charts

/// Finanzübersicht wie in der Web-App: Vermögen, Kennzahlen, Diagramme, Prognose, Konten.
struct DashboardView: View {
    @Environment(AppModel.self) private var app
    @State private var model = DashboardModel()
    @State private var customizing = false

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
                    if let d = model.data {
                        filterFields
                        HStack {
                            Label("\(Day.display(d.period.start)) – \(Day.display(d.period.end))", systemImage: "calendar")
                                .font(.footnote).foregroundStyle(Theme.muted)
                            Spacer()
                            Button { customizing = true } label: { Label("Dashboard anpassen", systemImage: "slider.horizontal.3") }
                                .buttonStyle(OutlineButtonStyle(tint: Theme.muted))
                        }
                    }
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
            .sheet(isPresented: $customizing) {
                if let data = model.data {
                    DashboardLayoutSheet(widgets: data.orderedWidgets) { await model.load(using: app.apiClient) }
                }
            }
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
            KpiCard(title: "Einnahmen", value: money(data.totals.income), comparison: data.comparisons.income, tone: .positive, icon: "arrow.down.left")
            KpiCard(title: "Ausgaben", value: money(data.totals.expense), comparison: data.comparisons.expense, icon: "arrow.up.right")
            KpiCard(title: "Cashflow", value: money(data.cashflow), comparison: data.comparisons.cashflow,
                    tone: data.cashflow < 0 ? .negative : .positive, icon: "arrow.left.arrow.right")
            KpiCard(title: "Sparrate",
                    value: data.savingsRate.map { ($0 / 100).formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))) } ?? "–",
                    comparison: data.comparisons.savings, icon: "chart.pie")
        }
        receivablesCard
    }

    @ViewBuilder private var bottom: some View {
        ForEach(data.orderedWidgets.filter(\.visible)) { widget in widgetView(widget.id) }
        DisclosureGroup("So werden deine Finanzdaten berechnet") {
            Text("Es zählen bezahlte Buchungen im gewählten Zeitraum sowie die Anfangssalden deiner Konten. Offene Beträge und Prognosen fließen nicht in das Vermögen ein.")
                .font(.footnote).foregroundStyle(Theme.muted).padding(.top, 6)
        }
        .font(.footnote).foregroundStyle(Theme.muted).tint(Theme.muted)
    }

    @ViewBuilder private func widgetView(_ id: String) -> some View {
        switch id {
        case "finance": CashflowChart(buckets: data.series.current, code: code)
        case "categories": CategoryChart(categories: data.categories, code: code)
        case "status": BudgetCard(budget: data.monthlyBudget, code: code) { editBudget = true }
        case "forecast": if data.forecast.available { forecast }
        case "upcoming": if !data.upcoming.isEmpty { upcoming }
        case "recent": if !data.recent.isEmpty { recent }
        case "insights": if !data.insights.isEmpty { insights }
        case "accounts": if !data.accounts.isEmpty { accounts }
        default: EmptyView()
        }
    }

    private var budgetSheet: some View {
        BudgetFormView(current: data.monthlyBudget?.amount) { await onChanged() }
    }

    private var netWorth: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("GESAMTVERMÖGEN").font(.caption.weight(.semibold)).tracking(1.4).foregroundStyle(Theme.muted)
                Spacer()
                Image(systemName: "wallet.bifold").foregroundStyle(Theme.muted).accessibilityHidden(true)
            }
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
            if data.series.current.count > 1 {
                Chart(data.series.current) { bucket in
                    AreaMark(x: .value("Tag", bucket.start), y: .value("Vermögen", bucket.balance))
                        .foregroundStyle(Theme.accent.opacity(0.12))
                    LineMark(x: .value("Tag", bucket.start), y: .value("Vermögen", bucket.balance))
                        .foregroundStyle(Theme.accent).interpolationMethod(.monotone)
                }
                .chartXAxis(.hidden).chartYAxis(.hidden)
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 56).padding(.vertical, 6)
                .accessibilityHidden(true)
            }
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
            HStack(alignment: .top) {
                PanelHeading(title: "Prognose Monatsende", subtitle: "Aus bekannten Zahlungen")
                Spacer()
                Badge(text: "Prognose")
            }
            row("Aktueller Kontostand", data.balance, .plain)
            row("Erwartete Einnahmen", data.forecast.income, .positive)
            row("Erwartete Ausgaben", data.forecast.expense, .negative)
            Divider().overlay(Theme.border)
            Text("Voraussichtlich am \(Day.display(data.forecast.end))").font(.footnote).foregroundStyle(Theme.muted)
            MoneyText(text: money(data.forecast.balance), tone: .plain).font(.system(size: 32, weight: .bold))
        }.card()
    }

    private var receivablesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Offene Forderungen").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                Spacer()
                Image(systemName: "list.bullet.rectangle").font(.footnote).foregroundStyle(Theme.muted).accessibilityHidden(true)
            }
            MoneyText(text: money(data.totals.receivables ?? 0), tone: .plain).font(.title2.weight(.bold))
            Text("Im gewählten Zeitraum · unbezahlt").font(.caption2).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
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
            PanelHeading(title: "Kommende Zahlungen", subtitle: "Bekannte Ausgaben bis Monatsende")
            ForEach(data.upcoming.prefix(8)) { payment in
                Divider().overlay(Theme.border)
                HStack(alignment: .center, spacing: 12) {
                    Text(Day.display(payment.date)).font(.caption).foregroundStyle(Theme.muted).frame(width: 48, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(payment.description).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    }
                    Spacer()
                    MoneyText(text: money(payment.amount), tone: .negative).font(.subheadline.weight(.semibold))
                }.accessibilityElement(children: .combine)
            }
        }.card()
    }

    private var insights: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeading(title: "Finanzielle Insights", subtitle: "Was deine Zahlen zeigen")
            ForEach(data.insights) { insight in
                HStack(alignment: .top, spacing: 12) {
                    IconTile(systemName: "lightbulb", tint: Theme.muted, size: 32)
                    Text(insight.text).font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
        }.card()
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeading(title: "Letzte Transaktionen", subtitle: "Im gewählten Zeitraum")
            ForEach(data.recent) { item in
                Divider().overlay(Theme.border)
                HStack(spacing: 12) {
                    IconTile(systemName: item.type == .income ? "banknote" : "house", tint: Theme.muted, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.description).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        Text([item.category, item.account].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        MoneyText(text: (item.type == .income ? "+" : "−") + money(item.grossAmount),
                                  tone: item.type == .income ? .positive : .negative).font(.subheadline.weight(.semibold))
                        Text(Day.display(item.date)).font(.caption).foregroundStyle(Theme.muted)
                    }
                }.accessibilityElement(children: .combine)
            }
        }.card()
    }

    private var accounts: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelHeading(title: "Konten", subtitle: "\(code) · Stand \(Day.display(data.period.end))")
            ForEach(data.accounts) { account in
                Divider().overlay(Theme.border)
                HStack(spacing: 10) {
                    Image(systemName: "building.columns").foregroundStyle(Theme.muted).accessibilityHidden(true)
                    Text(account.name).foregroundStyle(Theme.text)
                    Spacer()
                    MoneyText(text: money(account.balance), tone: account.balance < 0 ? .negative : .plain).fontWeight(.semibold)
                }.accessibilityElement(children: .combine)
            }
            Divider().overlay(Theme.border)
            HStack {
                Text("Gesamt in \(code)").foregroundStyle(Theme.muted)
                Spacer()
                MoneyText(text: money(data.balance), tone: .plain).fontWeight(.semibold)
            }.font(.subheadline)
        }.card()
    }
}

/// „Dashboard anpassen“: Bereiche ein- und ausblenden und sortieren, serverseitig gespeichert wie in der Web-App.
struct DashboardLayoutSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State var widgets: [DashboardData.Widget]
    let onSaved: () async -> Void
    @State private var error: String?
    @State private var saving = false

    init(widgets: [DashboardData.Widget], onSaved: @escaping () async -> Void) {
        _widgets = State(initialValue: widgets)
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            List {
                PanelHeading(title: "Dein Dashboard", subtitle: "Bereiche einblenden und über den Griff sortieren.").plainRow()
                ForEach($widgets) { $widget in
                    Toggle(widget.title, isOn: $widget.visible).tint(Theme.accent).foregroundStyle(Theme.text).cardRow()
                }
                .onMove { widgets.move(fromOffsets: $0, toOffset: $1) }
                if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.negative).plainRow() }
                VStack(spacing: 10) {
                    Button { Task { await save(reset: false) } } label: { Text("Layout speichern") }
                        .buttonStyle(PrimaryButtonStyle()).disabled(saving)
                    Button { Task { await save(reset: true) } } label: { Text("Standard wiederherstellen") }
                        .buttonStyle(OutlineButtonStyle(tint: Theme.muted)).disabled(saving)
                }
                .plainRow()
            }
            .themedCards()
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Dashboard anpassen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Schließen") { dismiss() } }
        }
    }

    private func save(reset: Bool) async {
        saving = true
        defer { saving = false }
        do {
            try await app.apiClient?.write("dashboard/layout", method: "PUT",
                                           body: DashboardLayoutPayload(widgets: reset ? [] : widgets))
            await onSaved()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
