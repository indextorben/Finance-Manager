import SwiftUI

struct AccountFormView: View {
    @Environment(AppModel.self) private var app
    let onSaved: () async -> Void
    @State private var name = ""
    @State private var type = "bank"
    @State private var opening = ""
    @State private var currency = "EUR"
    @State private var note = ""

    var body: some View {
        FormScaffold(title: "Neues Konto", canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                TextField("Kontoname, z. B. Geschäftskonto", text: $name)
                KeyPicker(title: "Kontotyp", choices: Choices.accountTypes, selection: $type)
                TextField("Anfangssaldo", text: $opening).keyboardType(.numbersAndPunctuation)
                TextField("Währung", text: $currency).textInputAutocapitalization(.characters).autocorrectionDisabled()
                TextField("Beschreibung (optional)", text: $note)
            }
        }
    }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        try await client.write("accounts", method: "POST", body: AccountCreate(
            name: name, type: type, openingBalance: opening, currency: currency.uppercased(),
            description: note.isEmpty ? nil : note))
        await onSaved()
    }
}

struct CategoryFormView: View {
    @Environment(AppModel.self) private var app
    let existing: CategoryInfo?
    let onSaved: () async -> Void
    @State private var name: String
    @State private var kind: String
    @State private var color: String
    @State private var icon: String

    init(existing: CategoryInfo?, onSaved: @escaping () async -> Void) {
        self.existing = existing
        self.onSaved = onSaved
        _name = State(initialValue: existing?.name ?? "")
        _kind = State(initialValue: existing?.kind ?? "expense")
        _color = State(initialValue: existing?.color ?? Choices.categoryColors[0])
        _icon = State(initialValue: existing?.icon ?? "tag")
    }

    var body: some View {
        FormScaffold(title: existing == nil ? "Neue Kategorie" : "Kategorie bearbeiten",
                     canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                TextField("Name", text: $name)
                KeyPicker(title: "Verwendung", choices: Choices.categoryKinds, selection: $kind)
                KeyPicker(title: "Symbol", choices: Choices.categoryIcons, selection: $icon)
            }
            Section("Farbe") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 14) {
                    ForEach(Choices.categoryColors, id: \.self) { hex in
                        Button { color = hex } label: {
                            Circle().fill(UInt32(hex.dropFirst(), radix: 16).map { Color(hex: $0) } ?? Theme.muted)
                                .frame(width: 34, height: 34)
                                .overlay(Circle().stroke(Theme.text, lineWidth: color == hex ? 3 : 0))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Farbe \(hex)")
                        .accessibilityAddTraits(color == hex ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        let body = CategoryPayload(name: name, kind: kind, color: color, icon: icon)
        if let existing { try await client.write("categories/\(existing.id)", method: "PUT", body: body) }
        else { try await client.write("categories", method: "POST", body: body) }
        await onSaved()
    }
}

struct RecurringFormView: View {
    @Environment(AppModel.self) private var app
    let existing: RecurringInfo?
    let onSaved: () async -> Void
    @State private var type: EntryType
    @State private var description: String
    @State private var amount: String
    @State private var frequency: String
    @State private var next: Date
    @State private var accountId: String?
    @State private var categoryId: String?
    @State private var priceTemplate: Bool

    init(existing: RecurringInfo?, onSaved: @escaping () async -> Void) {
        self.existing = existing
        self.onSaved = onSaved
        _type = State(initialValue: existing?.type ?? .expense)
        _description = State(initialValue: existing?.description ?? "")
        _amount = State(initialValue: existing.map { $0.amount.formatted(.number.precision(.fractionLength(2)).grouping(.never).locale(Locale(identifier: "de_DE"))) } ?? "")
        _frequency = State(initialValue: existing?.frequency ?? "monthly")
        _next = State(initialValue: existing.flatMap { Day.date(from: $0.nextDate) } ?? .now)
        _accountId = State(initialValue: existing?.accountId)
        _categoryId = State(initialValue: existing?.categoryId)
        _priceTemplate = State(initialValue: existing?.priceTemplate ?? false)
    }

    var body: some View {
        FormScaffold(title: existing == nil ? "Neue Standardbuchung" : "Standardbuchung bearbeiten",
                     canSave: !description.trimmingCharacters(in: .whitespaces).isEmpty && !amount.isEmpty, save: save) {
            Section {
                Picker("Art", selection: $type) { ForEach(EntryType.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented)
                TextField("Beschreibung, z. B. Miete", text: $description)
                TextField("Betrag", text: $amount).keyboardType(.decimalPad)
                KeyPicker(title: "Rhythmus", choices: Choices.frequencies, selection: $frequency)
                DatePicker("Nächster Termin", selection: $next, displayedComponents: .date)
            }
            Section {
                Picker("Konto", selection: $accountId) {
                    Text("Kein Konto").tag(String?.none)
                    ForEach(app.data?.accounts ?? []) { Text($0.name).tag(String?.some($0.id)) }
                }
                Picker("Kategorie", selection: $categoryId) {
                    Text("Keine Kategorie").tag(String?.none)
                    ForEach((app.data?.categories ?? []).filter { $0.fits(type) }) { Text($0.name).tag(String?.some($0.id)) }
                }
                Toggle("Preis bei Buchung abfragen", isOn: $priceTemplate)
            }
        }
    }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        let body = RecurringPayload(type: type, description: description, amount: amount, frequency: frequency,
                                    nextDate: Day.wireFormat(next), accountId: accountId, categoryId: categoryId,
                                    priceTemplate: priceTemplate)
        if let existing { try await client.write("recurring/\(existing.id)", method: "PUT", body: body) }
        else { try await client.write("recurring", method: "POST", body: body) }
        await onSaved()
    }
}
