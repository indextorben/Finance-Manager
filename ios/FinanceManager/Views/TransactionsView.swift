import SwiftUI

/// Buchungsliste wie die Seiten Einnahmen/Ausgaben/Transaktionen der Web-App.
struct TransactionsView: View {
    @Environment(AppModel.self) private var app
    @State private var model = TransactionsModel()

    private static let statuses = ["paid", "open", "overdue", "draft", "cancelled"]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Art", selection: $model.filter.type) {
                        Text("Alle").tag(EntryType?.none)
                        Text("Einnahmen").tag(EntryType?.some(.income))
                        Text("Ausgaben").tag(EntryType?.some(.expense))
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color.clear)
                if let error = model.error {
                    Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted)
                }
                Section {
                    ForEach(model.rows) { item in
                        NavigationLink(value: item) { TransactionLine(item: item) }
                    }
                    if model.canLoadMore {
                        ProgressView().frame(maxWidth: .infinity)
                            .task { await model.loadNext(using: app.apiClient) }
                    }
                } footer: {
                    if model.total > 0 { Text("\(model.total) Buchungen") }
                }
            }
            .themedList()
            .overlay {
                if model.rows.isEmpty && !model.isLoading && model.error == nil {
                    ContentUnavailableView("Keine Buchungen", systemImage: "tray",
                                           description: Text("Für diese Auswahl gibt es nichts zu sehen."))
                }
            }
            .navigationTitle("Buchungen")
            .navigationDestination(for: ServerTransaction.self) { item in
                TransactionDetailView(item: item) { await model.reload(using: app.apiClient) }
            }
            .searchable(text: $model.filter.search, prompt: "Beschreibung, Händler, Referenz")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("Status", selection: $model.filter.status) {
                        Text("Alle Status").tag(String?.none)
                        ForEach(Self.statuses, id: \.self) { key in
                            Text(ServerTransactionStatus.title(key)).tag(String?.some(key))
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
            .refreshable { await model.reload(using: app.apiClient) }
            .task(id: model.filter) {
                // Kleine Verzögerung, damit nicht bei jedem Buchstaben angefragt wird.
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                await model.reload(using: app.apiClient)
            }
        }
    }
}

enum ServerTransactionStatus {
    static func title(_ key: String) -> String {
        ["paid": "Bezahlt", "open": "Offen", "overdue": "Überfällig", "draft": "Entwurf", "cancelled": "Storniert"][key] ?? key
    }
}

struct TransactionLine: View {
    let item: ServerTransaction

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.description).foregroundStyle(Theme.text)
                Text([Day.display(item.date), item.category, item.status == "paid" ? nil : item.statusTitle]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(Theme.muted)
            }
            Spacer()
            MoneyText(text: (item.type == .income ? "+" : "−") + Money.format(item.gross, code: item.currency ?? "EUR"),
                      tone: item.type == .income ? .positive : .plain)
        }
        .accessibilityElement(children: .combine)
    }
}

struct TransactionDetailView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let item: ServerTransaction
    let onChange: () async -> Void
    @State private var editing = false
    @State private var confirmArchive = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.type.title).font(.caption).foregroundStyle(Theme.muted)
                    MoneyText(text: Money.format(item.gross, code: item.currency ?? "EUR"),
                              tone: item.type == .income ? .positive : .plain)
                        .font(.largeTitle.weight(.semibold)).minimumScaleFactor(0.6)
                    Text(item.description).font(.headline).foregroundStyle(Theme.text)
                }
                .accessibilityElement(children: .combine)
            }
            Section {
                line("Datum", Day.display(item.date))
                line("Bezahlt am", item.paymentDate.map(Day.display))
                line("Status", item.statusTitle)
                line("Bereich", item.scopeTitle)
                line("Konto", item.account)
                line("Kategorie", item.category)
                line("Händler", item.merchant)
                line("Referenz", item.reference)
                line("Rechnungsnummer", item.invoiceNumber)
            }
            if item.tax != 0 {
                Section("Beträge") {
                    line("Netto", Money.format(item.net, code: item.currency ?? "EUR"))
                    line("Steuer", Money.format(item.tax, code: item.currency ?? "EUR"))
                    line("Brutto", Money.format(item.gross, code: item.currency ?? "EUR"))
                }
            }
            if let notes = item.notes, !notes.isEmpty {
                Section("Notiz") { Text(notes) }
            }
        }
        .themedList()
        .navigationTitle("Buchung")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu("Aktionen", systemImage: "ellipsis.circle") {
                Button("Bearbeiten", systemImage: "pencil") { editing = true }
                Button("Archivieren", systemImage: "archivebox", role: .destructive) { confirmArchive = true }
            }
        }
        .sheet(isPresented: $editing) {
            TransactionEditView(item: item) { await onChange(); dismiss() }
        }
        .confirmationDialog("Buchung archivieren?", isPresented: $confirmArchive, titleVisibility: .visible) {
            Button("Archivieren", role: .destructive) {
                Task {
                    try? await app.apiClient?.write("transactions/\(item.id)", method: "DELETE")
                    await onChange()
                    dismiss()
                }
            }
        } message: { Text("Die Buchung wird ausgeblendet und kann nicht mehr bearbeitet werden.") }
    }

    @ViewBuilder private func line(_ title: String, _ value: String?) -> some View {
        if let value, !value.isEmpty { LabeledContent(title, value: value) }
    }
}
