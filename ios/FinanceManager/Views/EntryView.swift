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
            ScrollView {
                VStack(spacing: Theme.gap) {
                    PageHeader(eyebrow: "Erfassen", title: "Neue Transaktion", subtitle: "Betrag tippen, Vorschlag wählen, speichern.")
                    VStack(spacing: 12) {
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
                            Text("€").foregroundStyle(Theme.muted).accessibilityHidden(true)
                        }
                        .font(.system(size: amountSize, weight: .bold, design: .rounded))
                        .foregroundStyle(type == .income ? Theme.positive : Theme.text)
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                    }
                    .card()
                    VStack(alignment: .leading, spacing: 10) {
                        fieldLabel("Beschreibung")
                        TextField("Wofür?", text: $draft.text)
                            .focused($focus, equals: .description)
                            .submitLabel(.done)
                            .fieldBox()
                        if !suggestions.isEmpty { suggestionRow }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            fieldLabel("Kategorie")
                            Picker("Kategorie", selection: $draft.categoryID) {
                                Text("Ohne").tag(String?.none)
                                ForEach(categories) { Text($0.name).tag(String?.some($0.id)) }
                            }
                            .pickerStyle(.menu).tint(Theme.text).fieldBox()
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            fieldLabel("Konto")
                            Picker("Konto", selection: selectedAccount) {
                                Text("Ohne").tag("none")
                                ForEach(accounts) { Text($0.name).tag($0.id) }
                            }
                            .pickerStyle(.menu).tint(Theme.text).fieldBox()
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            fieldLabel("Datum")
                            DatePicker("Datum", selection: $date, displayedComponents: .date)
                                .labelsHidden().fieldBox()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                    if let message = error ?? model.notice {
                        Label(message, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .themedScreen()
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

    private func fieldLabel(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(Theme.muted)
    }

    private var suggestionRow: some View {
        ScrollView(.horizontal) {
            HStack {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion.description) { draft.apply(suggestion, categories: categories) }
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Theme.accent.opacity(0.12), in: Capsule())
                        .foregroundStyle(Theme.accent)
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
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!canSave)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.background)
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

private extension View {
    /// Eingabefeld wie `.form-control` der Web-App: umrandet, abgerundet, volle Breite.
    func fieldBox() -> some View {
        self.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius).stroke(Theme.border, lineWidth: 1))
    }
}
