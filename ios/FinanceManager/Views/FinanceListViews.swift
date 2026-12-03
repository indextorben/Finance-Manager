import SwiftUI

struct RecurringView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<RecurringInfo>(path: "recurring")
    @State private var editing: RecurringInfo?
    @State private var adding = false
    @State private var deleting: RecurringInfo?
    @State private var actionMessage: String?

    var body: some View {
        List {
            PageHeader(eyebrow: "Finanzen", title: "Standardbuchungen",
                       subtitle: "Gehalt, Miete, Abos und andere wiederkehrende Beträge einmal speichern und jederzeit buchen.").plainRow()
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            if list.hasLoaded {
                HStack {
                    SummaryChip(text: "\(list.items.filter(\.active).count) aktiv")
                    if list.items.contains(where: { !$0.active }) { SummaryChip(text: "\(list.items.filter { !$0.active }.count) pausiert") }
                }.plainRow()
            }
            ForEach(list.items) { item in card(item).cardRow() }
        }
        .themedCards()
        .overlay {
            if list.hasLoaded && list.items.isEmpty {
                ContentUnavailableView("Noch keine Standardbuchungen", systemImage: "repeat",
                                       description: Text("Lege wiederkehrende Beträge wie Miete oder Gehalt einmal an."))
            }
        }
        .navigationTitle("Standardbuchungen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Neue Standardbuchung", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { RecurringFormView(existing: nil) { await list.load(using: app.apiClient) } }
        .sheet(item: $editing) { item in RecurringFormView(existing: item) { await list.load(using: app.apiClient) } }
        .confirmationDialog("Standardbuchung löschen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { if let item = deleting { act(item, "recurring/\(item.id)", "DELETE") } }
        } message: { Text("Bereits erzeugte Buchungen bleiben erhalten.") }
        .alert("Standardbuchung", isPresented: Binding(get: { actionMessage != nil }, set: { if !$0 { actionMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(actionMessage ?? "") }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }

    private func card(_ item: RecurringInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                IconTile(systemName: "arrow.triangle.2.circlepath", tint: item.type == .income ? Theme.positive : Theme.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.description).font(.headline).foregroundStyle(Theme.text)
                    HStack(spacing: 6) {
                        Badge(text: item.type == .income ? "Einnahme" : "Ausgabe", color: item.type == .income ? Theme.positive : Theme.negative)
                        Badge(text: item.frequencyTitle)
                        if !item.active { Badge(text: "pausiert") }
                    }
                }
                Spacer(minLength: 0)
                MoneyText(text: (item.type == .income ? "+" : "−") + Money.format(item.amount, code: item.currency ?? "EUR"),
                          tone: item.type == .income ? .positive : .plain)
                    .font(.headline)
            }
            Text(["Nächster Termin: " + Day.display(item.nextDate), item.account, item.category].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(Theme.muted)
            if item.priceTemplate == true { Badge(text: "Preisvorlage", color: Theme.accent) }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    if item.active {
                        Button { act(item, "recurring/\(item.id)/book", "POST") } label: { Label("Jetzt buchen", systemImage: "checkmark.circle") }
                            .buttonStyle(CompactPrimaryButtonStyle())
                    }
                    Button { editing = item } label: { Label("Bearbeiten", systemImage: "pencil") }
                        .buttonStyle(OutlineButtonStyle(tint: Theme.accent))
                }
                HStack(spacing: 8) {
                    Button { act(item, "recurring/\(item.id)/toggle", "POST") } label: {
                        Label(item.active ? "Pausieren" : "Fortsetzen", systemImage: item.active ? "pause.circle" : "play.circle")
                    }
                    .buttonStyle(OutlineButtonStyle(tint: Theme.muted))
                    Button { deleting = item } label: { Image(systemName: "trash").accessibilityLabel("Löschen") }
                        .buttonStyle(OutlineButtonStyle(tint: Theme.negative))
                }
            }
        }
        .padding(.vertical, 6)
        .opacity(item.active ? 1 : 0.7)
    }

    private func act(_ item: RecurringInfo, _ path: String, _ method: String) {
        Task {
            do {
                try await app.apiClient?.write(path, method: method)
                if path.hasSuffix("/book") { actionMessage = "Die Standardbuchung wurde gebucht." }
            } catch {
                actionMessage = error.localizedDescription
            }
            await list.load(using: app.apiClient)
        }
    }
}

struct InvoicesView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<InvoiceInfo>(path: "invoices")
    @State private var adding = false

    var body: some View {
        List {
            PageHeader(eyebrow: nil, title: "Rechnungen", subtitle: "Rechnungsstatus und Forderungen verwalten.").plainRow()
            Button { adding = true } label: { Label("Rechnung", systemImage: "plus") }
                .buttonStyle(CompactPrimaryButtonStyle()).frame(maxWidth: .infinity, alignment: .leading).plainRow()
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            ForEach(list.items) { item in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.invoiceNumber).font(.headline).foregroundStyle(Theme.text)
                        Spacer()
                        MoneyText(text: Money.format(item.gross, code: item.currency ?? "EUR"),
                                  tone: item.status == "overdue" ? .negative : .plain).font(.headline)
                    }
                    HStack {
                        Text(item.customer ?? "—").foregroundStyle(Theme.muted)
                        Spacer()
                        Badge(status: item.status)
                    }
                    .font(.subheadline)
                    HStack {
                        Text("Datum \(Day.display(item.invoiceDate))")
                        Spacer()
                        Text("Fällig \(item.dueDate.map(Day.display) ?? "—")")
                    }
                    .font(.footnote).foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                .cardRow()
            }
        }
        .themedCards()
        .overlay {
            if list.hasLoaded && list.items.isEmpty {
                ContentUnavailableView("Noch keine Rechnungen", systemImage: "doc.text",
                                       description: Text("Mit „+ Rechnung“ legst du die erste an."))
            }
        }
        .navigationTitle("Rechnungen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Rechnung", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { InvoiceFormView { await list.load(using: app.apiClient) } }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }
}

struct TaxView: View {
    @Environment(AppModel.self) private var app
    @State private var overview: TaxOverview?
    @State private var error: String?
    @State private var editing = false

    var body: some View {
        List {
            PageHeader(eyebrow: nil, title: "Steuern", subtitle: nil).plainRow()
            InfoNote(text: "Vorbereitende Übersicht – keine Steuerberatung. Steuersätze und Behandlung sind vom Benutzer zu prüfen.").plainRow()
            if let error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            if let overview {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        PanelHeading(title: "Einstellungen")
                        Spacer()
                        Button { editing = true } label: { Label("Bearbeiten", systemImage: "pencil") }
                            .buttonStyle(OutlineButtonStyle(tint: Theme.accent))
                    }
                    LabeledContent("Steuerrücklage", value: overview.settings?.reservePercent.map(Self.percent) ?? "–")
                    LabeledContent("Standard-Steuersatz", value: overview.settings?.defaultTaxRate.map(Self.percent) ?? "–")
                }
                .padding(.vertical, 4)
                .cardRow()
                Section {
                    ForEach(overview.months) { month in monthCard(month, code: overview.currency ?? "EUR").cardRow() }
                } header: { PanelHeading(title: "Umsatzsteuer / Vorsteuer") }
            }
        }
        .themedCards()
        .overlay {
            if let overview, overview.months.isEmpty { ContentUnavailableView("Noch keine Steuerdaten", systemImage: "percent") }
        }
        .navigationTitle("Steuern")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editing) { TaxSettingsFormView(current: overview?.settings) { await load() } }
        .refreshable { await load() }
        .task { await load() }
    }

    private func monthCard(_ month: TaxOverview.Month, code: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Self.monthTitle(month.month)).font(.headline).foregroundStyle(Theme.text)
            line("USt.", month.outputTax ?? 0, code, .plain)
            line("Vorsteuer", month.inputTax ?? 0, code, .plain)
            Divider().overlay(Theme.border)
            line("Differenz", month.difference, code, month.difference < 0 ? .negative : .plain)
        }
        .font(.subheadline)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func line(_ title: String, _ value: Double, _ code: String, _ tone: MoneyText.Tone) -> some View {
        HStack { Text(title).foregroundStyle(Theme.muted); Spacer(); MoneyText(text: Money.format(value, code: code), tone: tone) }
    }

    private func load() async {
        guard let client = app.apiClient else { return }
        do { overview = try await client.get("tax", as: TaxOverview.self); error = nil }
        catch { self.error = error.localizedDescription }
    }

    private static func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(0...2)).locale(Locale(identifier: "de_DE")))
    }

    private static func monthTitle(_ month: String) -> String {
        Day.date(from: month + "-01")?.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "de_DE"))) ?? month
    }
}
