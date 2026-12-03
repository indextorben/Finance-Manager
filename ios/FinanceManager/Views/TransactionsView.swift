import SwiftUI

/// Reiter „Buchungen“.
struct TransactionsView: View {
    var body: some View {
        NavigationStack { TransactionsList(initial: TransactionFilter(), title: "Buchungen") }
    }
}

/// Buchungsliste wie die Seiten Einnahmen/Ausgaben/Transaktionen der Web-App (auch für ein einzelnes Konto).
struct TransactionsList: View {
    @Environment(AppModel.self) private var app
    @State private var model = TransactionsModel()
    @State private var showFilters = false
    @State private var exportFile: ExportFile?
    @State private var exportError: String?
    let initial: TransactionFilter
    let title: String

    var body: some View {
        List {
            PageHeader(eyebrow: "Finanzen", title: title == "Buchungen" ? "Transaktionen" : title,
                       subtitle: title == "Buchungen" ? "Einnahmen und Ausgaben zentral verwalten." : nil).plainRow()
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
                    NavigationLink(value: item) { TransactionLine(item: item) }.cardRow()
                }
                if model.canLoadMore {
                    ProgressView().frame(maxWidth: .infinity)
                        .task { await model.loadNext(using: app.apiClient) }
                }
            } footer: {
                if model.total > 0 { Text("\(model.total) Buchungen") }
            }
        }
        .themedCards()
        .overlay {
            if model.rows.isEmpty && !model.isLoading && model.error == nil {
                ContentUnavailableView("Keine Buchungen", systemImage: "tray",
                                       description: Text("Für diese Auswahl gibt es nichts zu sehen."))
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: ServerTransaction.self) { item in
            TransactionDetailView(item: item) { await model.reload(using: app.apiClient) }
        }
        .searchable(text: $model.filter.search, prompt: "Beschreibung, Händler, Referenz")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Exportieren", systemImage: "square.and.arrow.up") {
                    Button("CSV") { export("csv") }
                    Button("XLSX") { export("xlsx") }
                    Button("PDF") { export("pdf") }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Filter", systemImage: model.filter.activeCount > 0
                       ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") { showFilters = true }
                    .accessibilityValue(model.filter.activeCount > 0 ? "\(model.filter.activeCount) aktiv" : "")
            }
        }
        .sheet(isPresented: $showFilters) { TransactionFilterSheet(filter: $model.filter) }
        .sheet(item: $exportFile) { file in ShareSheet(url: file.url) }
        .alert("Export", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(exportError ?? "") }
        .refreshable { await model.reload(using: app.apiClient) }
        .onAppear { if model.filter == TransactionFilter() { model.filter = initial } }
        .task(id: model.filter) {
            // Kleine Verzögerung, damit nicht bei jedem Buchstaben angefragt wird.
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await model.reload(using: app.apiClient)
        }
    }
}

struct TransactionFilterSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: TransactionFilter

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Status", selection: $filter.status) {
                        Text("Alle Status").tag(String?.none)
                        ForEach(Choices.statuses, id: \.key) { Text($0.title).tag(String?.some($0.key)) }
                    }
                    Picker("Bereich", selection: $filter.scope) {
                        Text("Alle").tag(String?.none)
                        Text("Privat").tag(String?.some("private"))
                        Text("Geschäftlich").tag(String?.some("business"))
                    }
                    Picker("Konto", selection: $filter.account) {
                        Text("Alle Konten").tag(String?.none)
                        ForEach(app.data?.accounts ?? []) { Text($0.name).tag(String?.some($0.id)) }
                    }
                    Picker("Kategorie", selection: $filter.category) {
                        Text("Alle Kategorien").tag(String?.none)
                        Text("Ohne Kategorie").tag(String?.some("none"))
                        ForEach(app.data?.categories ?? []) { Text($0.name).tag(String?.some($0.id)) }
                    }
                }
                Section("Zeitraum") {
                    optionalDate("Von", $filter.start)
                    optionalDate("Bis", $filter.end)
                }
                Section { Toggle("Nur mögliche Duplikate", isOn: $filter.duplicatesOnly) }
                Section {
                    Button("Filter zurücksetzen", role: .destructive) {
                        let keep = filter.search
                        filter = TransactionFilter()
                        filter.search = keep
                    }
                }
            }
            .themedList()
            .navigationTitle("Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fertig") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private func optionalDate(_ title: String, _ binding: Binding<Date?>) -> some View {
        Toggle(title, isOn: Binding(get: { binding.wrappedValue != nil }, set: { binding.wrappedValue = $0 ? .now : nil }))
        if let value = binding.wrappedValue {
            DatePicker(title, selection: Binding(get: { value }, set: { binding.wrappedValue = $0 }), displayedComponents: .date)
                .labelsHidden()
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
        HStack(spacing: 12) {
            Image(systemName: item.type == .income ? "arrow.down.left" : "arrow.up.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(item.type == .income ? Theme.positive : Theme.accent)
                .frame(width: 36, height: 36)
                .background(Theme.subtle, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.description).foregroundStyle(Theme.text)
                HStack(spacing: 6) {
                    Text([Day.display(item.date), item.category].compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(Theme.muted)
                    if item.status != "paid" { Badge(status: item.status) }
                }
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

struct ExportFile: Identifiable {
    let url: URL
    var id: URL { url }
}

extension TransactionsList {
    /// Lädt den Export (wie /export/csv, /export/xlsx, /export/pdf der Web-App) und öffnet das Teilen-Blatt.
    fileprivate func export(_ format: String) {
        Task {
            do {
                guard let client = app.apiClient else { return }
                let data = try await client.download("export/\(format)")
                let url = FileManager.default.temporaryDirectory.appending(path: "finanzen.\(format)")
                try data.write(to: url, options: .atomic)
                exportFile = ExportFile(url: url)
            } catch { exportError = error.localizedDescription }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
