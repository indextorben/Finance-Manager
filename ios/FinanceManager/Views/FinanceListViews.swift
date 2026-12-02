import SwiftUI

/// Gemeinsamer Rahmen der einfachen Listenseiten.
private struct ListPage<Item: Decodable & Sendable & Identifiable, Row: View>: View {
    @Environment(AppModel.self) private var app
    let title: String
    let emptyTitle: String
    let icon: String
    @State var list: RemoteList<Item>
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        List {
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            ForEach(list.items) { item in row(item).accessibilityElement(children: .combine) }
        }
        .themedCards()
        .overlay {
            if list.hasLoaded && list.items.isEmpty { ContentUnavailableView(emptyTitle, systemImage: icon) }
        }
        .navigationTitle(title)
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }
}

private struct TitleDetailAmount: View {
    let title: String
    let detail: String
    let amount: String
    var tone: MoneyText.Tone = .plain
    var badge: String?
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Theme.text)
                HStack(spacing: 6) {
                    if let badge { Badge(status: badge) }
                    if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(Theme.muted) }
                }
            }
            Spacer()
            MoneyText(text: amount, tone: tone)
        }
    }
}

struct RecurringView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<RecurringInfo>(path: "recurring")
    @State private var editing: RecurringInfo?
    @State private var adding = false

    var body: some View {
        List {
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            ForEach(list.items) { item in
                TitleDetailAmount(
                    title: item.description,
                    detail: [item.frequencyTitle, "nächste: " + Day.display(item.nextDate), item.active ? nil : "pausiert"]
                        .compactMap { $0 }.joined(separator: " · "),
                    amount: (item.type == .income ? "+" : "−") + Money.format(item.amount, code: "EUR"),
                    tone: item.type == .income ? .positive : .plain)
                .opacity(item.active ? 1 : 0.6)
                .accessibilityElement(children: .combine)
                .contentShape(Rectangle())
                .onTapGesture { editing = item }
                .accessibilityAddTraits(.isButton)
                .swipeActions {
                    Button("Löschen", role: .destructive) { act(item, "recurring/\(item.id)", "DELETE") }
                    Button(item.active ? "Pausieren" : "Fortsetzen") { act(item, "recurring/\(item.id)/toggle", "POST") }
                        .tint(Theme.accent)
                }
            }
        }
        .themedCards()
        .overlay { if list.hasLoaded && list.items.isEmpty { ContentUnavailableView("Keine Standardbuchungen", systemImage: "repeat") } }
        .navigationTitle("Wiederkehrend")
        .toolbar { Button("Neue Standardbuchung", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { RecurringFormView(existing: nil) { await list.load(using: app.apiClient) } }
        .sheet(item: $editing) { item in RecurringFormView(existing: item) { await list.load(using: app.apiClient) } }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }

    private func act(_ item: RecurringInfo, _ path: String, _ method: String) {
        Task {
            try? await app.apiClient?.write(path, method: method)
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
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            ForEach(list.items) { item in
                TitleDetailAmount(
                    title: item.customer.map { "\(item.invoiceNumber) · \($0)" } ?? item.invoiceNumber,
                    detail: item.dueDate.map { "fällig " + Day.display($0) } ?? "",
                    amount: Money.format(item.gross, code: "EUR"),
                    tone: item.status == "overdue" ? .negative : .plain,
                    badge: item.status)
                .accessibilityElement(children: .combine)
            }
        }
        .themedCards()
        .overlay { if list.hasLoaded && list.items.isEmpty { ContentUnavailableView("Keine Rechnungen", systemImage: "doc.text") } }
        .navigationTitle("Rechnungen")
        .toolbar { Button("Neue Rechnung", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { InvoiceFormView { await list.load(using: app.apiClient) } }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }
}

struct ReceiptsView: View {
    var body: some View {
        ListPage(title: "Belege", emptyTitle: "Keine Belege", icon: "paperclip",
                 list: RemoteList<ReceiptInfo>(path: "receipts")) { item in
            VStack(alignment: .leading, spacing: 2) {
                Text(item.originalName).foregroundStyle(Theme.text)
                Text([Day.display(item.created), item.transactionDescription, item.sizeBytes.map { Self.size($0) }]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(Theme.muted)
            }
        }
    }

    private static func size(_ bytes: Double) -> String {
        Int64(bytes).formatted(.byteCount(style: .file).locale(Locale(identifier: "de_DE")))
    }
}

struct TaxView: View {
    @Environment(AppModel.self) private var app
    @State private var overview: TaxOverview?
    @State private var error: String?

    var body: some View {
        List {
            if let error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            if let settings = overview?.settings {
                Section("Einstellungen") {
                    LabeledContent("Steuerrücklage", value: settings.reservePercent.map { Self.percent($0) } ?? "–")
                    LabeledContent("Standard-Steuersatz", value: settings.defaultTaxRate.map { Self.percent($0) } ?? "–")
                }
            }
            Section("Umsatzsteuer je Monat") {
                ForEach(overview?.months ?? []) { month in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(month.month).font(.headline).foregroundStyle(Theme.text)
                        HStack { Text("USt.").foregroundStyle(Theme.muted); Spacer(); MoneyText(text: Money.format(month.outputTax ?? 0, code: "EUR")) }
                        HStack { Text("Vorsteuer").foregroundStyle(Theme.muted); Spacer(); MoneyText(text: Money.format(month.inputTax ?? 0, code: "EUR")) }
                        HStack { Text("Differenz").foregroundStyle(Theme.muted); Spacer(); MoneyText(text: Money.format(month.difference, code: "EUR"), tone: month.difference < 0 ? .negative : .plain) }
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .themedList()
        .overlay {
            if let overview, overview.months.isEmpty { ContentUnavailableView("Keine Steuerdaten", systemImage: "percent") }
        }
        .navigationTitle("Steuer")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        guard let client = app.apiClient else { return }
        do { overview = try await client.get("tax", as: TaxOverview.self); error = nil }
        catch { self.error = error.localizedDescription }
    }

    private static func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(0...2)).locale(Locale(identifier: "de_DE")))
    }
}
