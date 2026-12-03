import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false

    var body: some View {
        NavigationStack {
            List {
                PageHeader(eyebrow: "Aktivität", title: "Verlauf", subtitle: "Dein Monat und die zuletzt gebuchten Transaktionen.").plainRow()
                if let notice = model.notice {
                    Label(notice, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow()
                }
                if let month = model.data?.month {
                    HStack(spacing: Theme.gap) {
                        summary("Einnahmen", month.income, "arrow.down.left", .positive)
                        summary("Ausgaben", month.expense, "arrow.up.right", .plain)
                    }
                    .plainRow()
                }
                if !model.outbox.isEmpty {
                    PanelHeading(title: "Noch nicht übertragen", subtitle: "Wird gesendet, sobald die Verbindung steht").plainRow()
                    ForEach(model.outbox) { entry in
                        TransactionRow(
                            title: entry.payload.description,
                            detail: entry.failure ?? "Wartet auf Verbindung",
                            amount: entry.payload.amount, type: entry.payload.type)
                        .cardRow()
                        .swipeActions {
                            Button("Verwerfen", role: .destructive) { model.discard(entry) }
                            Button("Erneut") { Task { await model.retry(entry) } }
                        }
                    }
                }
                if !(model.data?.recent.isEmpty ?? true) {
                    PanelHeading(title: "Zuletzt gebucht", subtitle: "Nach links wischen zum Archivieren").plainRow()
                }
                ForEach(model.data?.recent ?? []) { item in
                    TransactionRow(
                        title: item.description,
                        detail: [Day.display(item.date), item.category].compactMap { $0 }.joined(separator: " · "),
                        amount: item.amount, type: item.type)
                    .cardRow()
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Archivieren", role: .destructive) { Task { await model.delete(item) } }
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
            .navigationBarTitleDisplayMode(.inline)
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

extension HistoryView {
    private func summary(_ title: String, _ value: String, _ icon: String, _ tone: MoneyText.Tone) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                Spacer()
                Image(systemName: icon).font(.footnote).foregroundStyle(Theme.muted).accessibilityHidden(true)
            }
            MoneyText(text: Money.display(value), tone: tone).font(.title3.weight(.semibold)).minimumScaleFactor(0.6).lineLimit(1)
            Text("Dieser Monat").font(.caption2).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}

private struct TransactionRow: View {
    let title: String
    let detail: String
    let amount: String
    let type: EntryType

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text(detail).font(.footnote).foregroundStyle(Theme.muted)
            }
            Spacer()
            Text((type == .income ? "+" : "−") + Money.display(amount))
                .monospacedDigit()
                .fontWeight(.semibold)
                .foregroundStyle(type == .income ? Theme.positive : Theme.text)
        }
        .accessibilityElement(children: .combine)
    }
}
