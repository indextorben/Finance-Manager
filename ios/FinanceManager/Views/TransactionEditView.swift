import SwiftUI

/// Buchung bearbeiten (wie das Bearbeiten-Fenster der Web-App).
struct TransactionEditView: View {
    @Environment(AppModel.self) private var app
    let item: ServerTransaction
    let onSaved: () async -> Void

    @State private var type: EntryType
    @State private var date: Date
    @State private var description: String
    @State private var net: String
    @State private var tax: String
    @State private var status: String
    @State private var scope: String
    @State private var taxRelevant: Bool
    @State private var accountId: String?
    @State private var categoryId: String?
    @State private var confirmDuplicate = false
    @State private var duplicateAsked = false

    init(item: ServerTransaction, onSaved: @escaping () async -> Void) {
        self.item = item
        self.onSaved = onSaved
        _type = State(initialValue: item.type)
        _date = State(initialValue: Day.date(from: item.date) ?? .now)
        _description = State(initialValue: item.description)
        _net = State(initialValue: Self.edit(item.net))
        _tax = State(initialValue: Self.edit(item.tax))
        _status = State(initialValue: item.status)
        _scope = State(initialValue: item.scope)
        _taxRelevant = State(initialValue: item.taxRelevant)
        _accountId = State(initialValue: item.accountId)
        _categoryId = State(initialValue: item.categoryId)
    }

    private static func edit(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)).grouping(.never).locale(Locale(identifier: "de_DE")))
    }

    private var categories: [EntryCategory] { (app.data?.categories ?? []).filter { $0.fits(type) } }

    var body: some View {
        FormScaffold(title: "Buchung bearbeiten", canSave: !description.trimmingCharacters(in: .whitespaces).isEmpty && !net.isEmpty, save: save) {
            Section {
                Picker("Art", selection: $type) { ForEach(EntryType.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented)
                TextField("Bezeichnung", text: $description)
                DatePicker("Datum", selection: $date, displayedComponents: .date)
            }
            Section("Betrag") {
                TextField("Netto", text: $net).keyboardType(.decimalPad)
                TextField("Steuer", text: $tax).keyboardType(.decimalPad)
            }
            Section {
                KeyPicker(title: "Status", choices: Choices.statuses, selection: $status)
                KeyPicker(title: "Bereich", choices: [("private", "Privat"), ("business", "Geschäftlich")], selection: $scope)
                Toggle("Steuerrelevant", isOn: $taxRelevant)
                Picker("Konto", selection: $accountId) {
                    Text("Kein Konto").tag(String?.none)
                    ForEach(app.data?.accounts ?? []) { Text($0.name).tag(String?.some($0.id)) }
                }
                Picker("Kategorie", selection: $categoryId) {
                    Text("Keine Kategorie").tag(String?.none)
                    ForEach(categories) { Text($0.name).tag(String?.some($0.id)) }
                }
            }
        }
        .alert("Gleiche Buchung vorhanden", isPresented: $duplicateAsked) {
            Button("Trotzdem speichern") { confirmDuplicate = true }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Es gibt schon eine Buchung mit gleichem Datum, Betrag und gleicher Bezeichnung. Nach „Trotzdem speichern“ noch einmal auf Sichern tippen.")
        }
    }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        let body = TransactionUpdate(
            type: type, date: Day.wireFormat(date), description: description, net: net, tax: tax,
            status: status, scope: scope, taxRelevant: taxRelevant, accountId: accountId,
            categoryId: categoryId, confirmDuplicate: confirmDuplicate ? true : nil)
        do { try await client.write("transactions/\(item.id)", method: "PUT", body: body) }
        catch APIError.rejected(let message) where message.contains("gleiche Buchung") {
            duplicateAsked = true
            throw APIError.rejected(message)
        }
        await onSaved()
    }
}
