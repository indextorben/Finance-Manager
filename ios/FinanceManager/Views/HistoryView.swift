import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false

    var body: some View {
        NavigationStack {
            List {
                if let notice = model.notice {
                    Section { Label(notice, systemImage: "wifi.exclamationmark").foregroundStyle(.secondary) }
                }
                if let month = model.data?.month {
                    Section("Dieser Monat") {
                        LabeledContent("Einnahmen", value: Money.display(month.income))
                        LabeledContent("Ausgaben", value: Money.display(month.expense))
                    }
                }
                if !model.outbox.isEmpty {
                    Section("Noch nicht übertragen") {
                        ForEach(model.outbox) { entry in
                            TransactionRow(
                                title: entry.payload.description,
                                detail: entry.failure ?? "Wartet auf Verbindung",
                                amount: entry.payload.amount, type: entry.payload.type)
                            .swipeActions {
                                Button("Verwerfen", role: .destructive) { model.discard(entry) }
                                Button("Erneut") { Task { await model.retry(entry) } }
                            }
                        }
                    }
                }
                Section("Zuletzt gebucht") {
                    ForEach(model.data?.recent ?? []) { item in
                        TransactionRow(
                            title: item.description,
                            detail: [Day.display(item.date), item.category].compactMap { $0 }.joined(separator: " · "),
                            amount: item.amount, type: item.type)
                        .swipeActions(allowsFullSwipe: false) {
                            Button("Archivieren", role: .destructive) { Task { await model.delete(item) } }
                        }
                    }
                }
            }
            .overlay {
                if model.outbox.isEmpty && (model.data?.recent.isEmpty ?? true) {
                    ContentUnavailableView("Noch keine Buchungen", systemImage: "tray",
                                           description: Text("Zum Aktualisieren nach unten ziehen."))
                }
            }
            .refreshable { await model.refresh() }
            .themedCards()
            .navigationTitle("Verlauf")
            .toolbar {
                Button("Abmelden", systemImage: "rectangle.portrait.and.arrow.right") { confirmSignOut = true }
            }
            .confirmationDialog("Wirklich abmelden?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Abmelden", role: .destructive) { Task { await model.signOut() } }
            } message: {
                Text(model.outbox.isEmpty
                     ? "Danach ist eine neue Anmeldung nötig."
                     : "\(model.outbox.count) noch nicht übertragene Buchungen gehen dabei verloren.")
            }
        }
    }
}

private struct TransactionRow: View {
    let title: String
    let detail: String
    let amount: String
    let type: EntryType

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Text((type == .income ? "+" : "−") + Money.display(amount))
                .monospacedDigit()
                .foregroundStyle(type == .income ? Theme.positive : Theme.text)
        }
        .accessibilityElement(children: .combine)
    }
}
