import SwiftUI

/// Hauptnavigation: vier Reiter plus „Mehr“ für alle übrigen Seiten der Web-App.
struct RootTabs: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Label("Übersicht", systemImage: "chart.pie.fill") }
            TransactionsView()
                .tabItem { Label("Buchungen", systemImage: "arrow.left.arrow.right") }
            EntryView()
                .tabItem { Label("Erfassen", systemImage: "plus.circle.fill") }
            HistoryView()
                .tabItem { Label("Verlauf", systemImage: "list.bullet") }
                .badge(model.outbox.count)
            MoreView()
                .tabItem { Label("Mehr", systemImage: "ellipsis.circle") }
        }
    }
}

/// Eine Seite der Web-App, die auf dem Handy gezeigt wird.
struct MoreItem: Identifiable {
    let id: String
    let title: String
    let icon: String
    let destination: AnyView
}

struct MoreView: View {
    /// Wird mit jeder fertigen Seite länger (Reihenfolge wie in `ios/PARITAET.md`).
    private var items: [MoreItem] { [
        MoreItem(id: "accounts", title: "Konten", icon: "building.columns", destination: AnyView(AccountsView())),
        MoreItem(id: "categories", title: "Kategorien", icon: "tag", destination: AnyView(CategoriesView())),
        MoreItem(id: "recurring", title: "Wiederkehrend", icon: "repeat", destination: AnyView(RecurringView())),
        MoreItem(id: "invoices", title: "Rechnungen", icon: "doc.text", destination: AnyView(InvoicesView())),
        MoreItem(id: "receipts", title: "Belege", icon: "paperclip", destination: AnyView(ReceiptsView())),
        MoreItem(id: "tax", title: "Steuer", icon: "percent", destination: AnyView(TaxView()))
    ] }

    var body: some View {
        NavigationStack {
            List {
                if items.isEmpty {
                    ContentUnavailableView("Noch keine weiteren Seiten", systemImage: "square.grid.2x2",
                                           description: Text("Weitere Seiten der Web-App folgen."))
                }
                ForEach(items) { item in
                    NavigationLink { item.destination } label: { Label(item.title, systemImage: item.icon) }
                }
            }
            .themedList()
            .navigationTitle("Mehr")
        }
    }
}
