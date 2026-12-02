import SwiftUI

/// Die laufende Eingabe. Als Referenztyp, damit Aktionen in Listenzeilen immer den
/// aktuellen Stand lesen.
@MainActor
@Observable
final class EntryDraft {
    var amount = ""
    var text = ""
    var categoryID: String?

    /// Ein Vorschlag füllt Kategorie und, nur falls noch leer, den zuletzt gezahlten Betrag.
    func apply(_ suggestion: Suggestion, categories: [EntryCategory]) {
        text = suggestion.description
        if let id = suggestion.categoryId, categories.contains(where: { $0.id == id }) { categoryID = id }
        if amount.isEmpty, let last = suggestion.amount { amount = last.replacingOccurrences(of: ".", with: ",") }
    }
}

/// Der Startbildschirm: Betrag tippen, Vorschlag antippen, speichern.
struct EntryView: View {
    private enum Field { case amount, description }

    @Environment(AppModel.self) private var model
    @State private var type = EntryType.expense
    @State private var draft = EntryDraft()
    @State private var date = Date.now
    @AppStorage("lastAccount") private var accountID = ""
    @State private var savedCount = 0
    @State private var justSaved = false
    @State private var error: String?
    @FocusState private var focus: Field?
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize = 52.0

    private var cents: Int? { Money.cents(from: draft.amount) }
    private var trimmed: String { draft.text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { cents != nil && !trimmed.isEmpty }
    private var accounts: [Account] { model.data?.accounts ?? [] }
    /// Ohne frühere Wahl das erste Konto, damit Kontostände stimmen. "none" heißt bewusst ohne.
    private var selectedAccount: Binding<String> {
        Binding {
            if accountID == "none" || accounts.contains(where: { $0.id == accountID }) { return accountID }
            return accounts.first?.id ?? "none"
        } set: { accountID = $0 }
    }
    private var categories: [EntryCategory] { (model.data?.categories ?? []).filter { $0.fits(type) } }

    private var suggestions: [Suggestion] {
        let all = model.data?.suggestions[type] ?? []
        let matches = trimmed.isEmpty ? all : all.filter {
            $0.description.localizedStandardContains(trimmed) && $0.description != trimmed
        }
        return Array(matches.prefix(8))
    }

    var body: some View {
        @Bindable var draft = draft
        return NavigationStack {
            Form {
                Section {
                    Picker("Art", selection: $type) {
                        ForEach(EntryType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    HStack(alignment: .firstTextBaseline) {
                        TextField("0,00", text: $draft.amount)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focus, equals: .amount)
                            .accessibilityLabel("Betrag in Euro")
                        Text("€").foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    .font(.system(size: amountSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                }
                Section {
                    TextField("Wofür?", text: $draft.text)
                        .focused($focus, equals: .description)
                        .submitLabel(.done)
                    if !suggestions.isEmpty { suggestionRow }
                }
                Section {
                    Picker("Kategorie", selection: $draft.categoryID) {
                        Text("Ohne").tag(String?.none)
                        ForEach(categories) { Text($0.name).tag(String?.some($0.id)) }
                    }
                    Picker("Konto", selection: selectedAccount) {
                        Text("Ohne").tag("none")
                        ForEach(accounts) { Text($0.name).tag($0.id) }
                    }
                    DatePicker("Datum", selection: $date, displayedComponents: .date)
                }
                if let message = error ?? model.notice {
                    Section { Label(message, systemImage: "wifi.exclamationmark").foregroundStyle(.secondary) }
                }
            }
            .listSectionSpacing(.compact)
            .contentMargins(.top, 8, for: .scrollContent)
            .navigationTitle("Erfassen")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { saveButton }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fertig") { focus = nil }
                }
            }
            .onChange(of: type) { draft.categoryID = nil }
            .onAppear { focus = .amount }
            .sensoryFeedback(.success, trigger: savedCount)
            .task(id: savedCount) {
                guard savedCount > 0 else { return }
                justSaved = true
                try? await Task.sleep(for: .seconds(2))
                justSaved = false
            }
        }
    }

    private var suggestionRow: some View {
        ScrollView(.horizontal) {
            HStack {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion.description) { draft.apply(suggestion, categories: categories) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var saveTitle: String {
        if let cents { return "\(Money.display(Money.wireFormat(cents: cents))) speichern" }
        return justSaved ? "Gespeichert ✓" : "Speichern"
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(saveTitle)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!canSave)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func save() {
        guard let cents, !trimmed.isEmpty else { return }
        let account = selectedAccount.wrappedValue == "none" ? nil : selectedAccount.wrappedValue
        do {
            try model.add(.init(
                id: UUID().uuidString.lowercased(), type: type, amount: Money.wireFormat(cents: cents),
                description: trimmed, date: Day.wireFormat(date), accountId: account, categoryId: draft.categoryID))
        } catch {
            self.error = "Konnte nicht gespeichert werden: \(error.localizedDescription)"
            return
        }
        error = nil
        draft.amount = ""
        draft.text = ""
        draft.categoryID = nil
        date = .now
        focus = .amount
        savedCount += 1
        Task { await model.refresh() }
    }
}
