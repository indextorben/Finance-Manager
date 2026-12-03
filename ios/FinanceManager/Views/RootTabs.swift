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
    @Environment(AppModel.self) private var app
    @State private var isAdmin = false

    /// Reihenfolge wie in der Seitenleiste der Web-App. Der Server prüft die Rolle zusätzlich.
    private var items: [MoreItem] {
        var result = [
            MoreItem(id: "search", title: "Suche", icon: "magnifyingglass", destination: AnyView(SearchView())),
            MoreItem(id: "accounts", title: "Konten", icon: "building.columns", destination: AnyView(AccountsView())),
            MoreItem(id: "categories", title: "Kategorien", icon: "tag", destination: AnyView(CategoriesView())),
            MoreItem(id: "recurring", title: "Wiederkehrend", icon: "repeat", destination: AnyView(RecurringView())),
            MoreItem(id: "invoices", title: "Rechnungen", icon: "doc.text", destination: AnyView(InvoicesView())),
            MoreItem(id: "receipts", title: "Belege", icon: "paperclip", destination: AnyView(ReceiptsView())),
            MoreItem(id: "tax", title: "Steuer", icon: "percent", destination: AnyView(TaxView())),
            MoreItem(id: "customers", title: "Kunden", icon: "person.2", destination: AnyView(MasterDataView(kind: "customers", title: "Kunden", icon: "person.2"))),
            MoreItem(id: "suppliers", title: "Lieferanten", icon: "shippingbox", destination: AnyView(MasterDataView(kind: "suppliers", title: "Lieferanten", icon: "shippingbox"))),
            MoreItem(id: "projects", title: "Projekte", icon: "folder", destination: AnyView(MasterDataView(kind: "projects", title: "Projekte", icon: "folder"))),
            MoreItem(id: "imports", title: "Import", icon: "square.and.arrow.down", destination: AnyView(ImportsView())),
            MoreItem(id: "audit", title: "Protokoll", icon: "clock.arrow.circlepath", destination: AnyView(AuditView()))
        ]
        if isAdmin {
            result.append(MoreItem(id: "updates", title: "Updates", icon: "icloud.and.arrow.down", destination: AnyView(UpdatesView())))
            result.append(MoreItem(id: "users", title: "Benutzer", icon: "person.badge.shield.checkmark", destination: AnyView(UsersView())))
        }
        result.append(MoreItem(id: "account", title: "Konto", icon: "person.crop.circle", destination: AnyView(AccountView())))
        return result
    }

    var body: some View {
        NavigationStack {
            List(items) { item in
                NavigationLink { item.destination } label: { Label(item.title, systemImage: item.icon) }
                    .cardRow()
            }
            .themedCards()
            .navigationTitle("Mehr")
            .task {
                guard let client = app.apiClient,
                      let profile = try? await client.get("account", as: AccountProfile.self) else { return }
                isAdmin = profile.isAdmin
            }
        }
    }
}
