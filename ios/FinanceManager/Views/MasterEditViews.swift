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

/// Neuer Kunde, Lieferant oder neues Projekt (Felder wie in der Web-App).
struct MasterFormView: View {
    @Environment(AppModel.self) private var app
    let kind: String
    let title: String
    let onSaved: () async -> Void
    @State private var name = ""
    @State private var company = ""
    @State private var email = ""
    @State private var phone = ""
    @State private var address = ""
    @State private var taxInfo = ""
    @State private var note = ""

    private var isProject: Bool { kind == "projects" }

    var body: some View {
        FormScaffold(title: "Neu: \(title)", canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
            Section {
                TextField("Name", text: $name)
                if isProject {
                    TextField("Beschreibung", text: $note, axis: .vertical)
                } else {
                    TextField("Firma", text: $company)
                    TextField("E-Mail", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                    TextField("Telefon", text: $phone).keyboardType(.phonePad)
                    TextField("Adresse", text: $address, axis: .vertical)
                    TextField("Steuerangaben", text: $taxInfo)
                    TextField("Notizen", text: $note, axis: .vertical)
                }
            }
        }
    }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        let body = MasterPayload(name: name, company: company, email: email, phone: phone, address: address,
                                 taxInfo: taxInfo, notes: isProject ? "" : note, description: isProject ? note : "")
        try await client.write("master/\(kind)", method: "POST", body: body)
        await onSaved()
    }
}

struct InvoiceFormView: View {
    @Environment(AppModel.self) private var app
    let onSaved: () async -> Void
    @State private var number = ""
    @State private var invoiceDate = Date.now
    @State private var hasDue = false
    @State private var dueDate = Date.now.addingTimeInterval(14 * 86400)
    @State private var net = ""
    @State private var tax = ""
    @State private var status = "draft"
    @State private var customerId: String?
    @State private var note = ""
    @State private var customers: [MasterItem] = []

    var body: some View {
        FormScaffold(title: "Neue Rechnung", canSave: !number.trimmingCharacters(in: .whitespaces).isEmpty && !net.isEmpty, save: save) {
            Section {
                TextField("Rechnungsnummer", text: $number)
                Picker("Kunde", selection: $customerId) {
                    Text("Kein Kunde").tag(String?.none)
                    ForEach(customers) { Text($0.name).tag(String?.some($0.id)) }
                }
                DatePicker("Rechnungsdatum", selection: $invoiceDate, displayedComponents: .date)
                Toggle("Fälligkeitsdatum", isOn: $hasDue)
                if hasDue { DatePicker("Fällig am", selection: $dueDate, displayedComponents: .date) }
                KeyPicker(title: "Status", choices: Choices.statuses, selection: $status)
            }
            Section("Betrag") {
                TextField("Netto", text: $net).keyboardType(.decimalPad)
                TextField("Steuer", text: $tax).keyboardType(.decimalPad)
            }
            Section { TextField("Notizen", text: $note, axis: .vertical) }
        }
        .task { customers = (try? await app.apiClient?.get("master/customers", as: [MasterItem].self)) ?? [] }
    }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        try await client.write("invoices", method: "POST", body: InvoicePayload(
            invoiceNumber: number, invoiceDate: Day.wireFormat(invoiceDate), dueDate: hasDue ? Day.wireFormat(dueDate) : nil,
            net: net, tax: tax, status: status, customerId: customerId, notes: note.isEmpty ? nil : note))
        await onSaved()
    }
}

/// Eigenes Profil ändern. Passwort und Rolle lassen sich hier bewusst nicht ändern.
struct ProfileFormView: View {
    @Environment(AppModel.self) private var app
    let profile: AccountProfile
    let onSaved: () async -> Void
    @State private var name: String
    @State private var email: String
    @State private var theme: String
    @State private var currency: String

    init(profile: AccountProfile, onSaved: @escaping () async -> Void) {
        self.profile = profile
        self.onSaved = onSaved
        _name = State(initialValue: profile.name)
        _email = State(initialValue: profile.email)
        _theme = State(initialValue: profile.theme)
        _currency = State(initialValue: profile.currency)
    }

    var body: some View {
        FormScaffold(title: "Profil bearbeiten", canSave: !name.isEmpty && !email.isEmpty, save: save) {
            Section {
                TextField("Name", text: $name)
                TextField("E-Mail", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                KeyPicker(title: "Darstellung (Web)", choices: [("system", "System"), ("light", "Hell"), ("dark", "Dunkel")], selection: $theme)
                TextField("Währung", text: $currency).textInputAutocapitalization(.characters).autocorrectionDisabled()
            } footer: {
                Text("Die App folgt immer der Darstellung des iPhones. Passwort ändern geht nur in der Web-App.")
            }
        }
    }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        try await client.write("account", method: "PUT", body: ProfilePayload(
            name: name.trimmingCharacters(in: .whitespaces), email: email.trimmingCharacters(in: .whitespaces),
            theme: theme, currency: currency.uppercased()))
        await onSaved()
    }
}

struct BudgetFormView: View {
    @Environment(AppModel.self) private var app
    let onSaved: () async -> Void
    @State private var amount: String

    init(current: Double?, onSaved: @escaping () async -> Void) {
        self.onSaved = onSaved
        _amount = State(initialValue: current.map { $0.formatted(.number.precision(.fractionLength(2)).grouping(.never).locale(Locale(identifier: "de_DE"))) } ?? "")
    }

    var body: some View {
        FormScaffold(title: "Monatsbudget", canSave: !amount.isEmpty, save: save) {
            Section { TextField("Betrag pro Monat", text: $amount).keyboardType(.decimalPad) }
        }
        .presentationDetents([.medium])
    }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        try await client.write("dashboard/budget", method: "PUT", body: BudgetPayload(amount: amount))
        await onSaved()
    }
}

struct TaxSettingsFormView: View {
    @Environment(AppModel.self) private var app
    let current: TaxOverview.Settings?
    let onSaved: () async -> Void
    @State private var reserve: String
    @State private var rate: String

    init(current: TaxOverview.Settings?, onSaved: @escaping () async -> Void) {
        self.current = current
        self.onSaved = onSaved
        func text(_ value: Double?) -> String {
            value.map { $0.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "de_DE"))) } ?? ""
        }
        _reserve = State(initialValue: text(current?.reservePercent))
        _rate = State(initialValue: text(current?.defaultTaxRate))
    }

    var body: some View {
        FormScaffold(title: "Steuer-Einstellungen", canSave: !reserve.isEmpty && !rate.isEmpty, save: save) {
            Section {
                TextField("Rücklage in %", text: $reserve).keyboardType(.decimalPad)
                TextField("Standard-Steuersatz in %", text: $rate).keyboardType(.decimalPad)
            } footer: { Text("Werte zwischen 0 und 100.") }
        }
        .presentationDetents([.medium])
    }

    private func save() async throws {
        guard let client = app.apiClient else { throw APIError.unreachable("Nicht angemeldet.") }
        try await client.write("tax/settings", method: "PUT", body: TaxSettingsPayload(reservePercent: reserve, defaultTaxRate: rate))
        await onSaved()
    }
}
