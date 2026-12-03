import SwiftUI

/// Konten mit Salden (Seite „Konten“ der Web-App): Karte je Konto mit Typ, Saldo und Anfangssaldo.
struct AccountsView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<AccountInfo>(path: "accounts")
    @State private var adding = false

    var body: some View {
        List {
            PageHeader(eyebrow: "Organisation", title: "Konten",
                       subtitle: "Bankkonten, Kreditkarten, PayPal und Bargeld mit Anfangssaldo verwalten.").plainRow()
            Button { adding = true } label: { Label("Konto hinzufügen", systemImage: "plus") }
                .buttonStyle(CompactPrimaryButtonStyle()).frame(maxWidth: .infinity, alignment: .leading).plainRow()
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            ForEach(list.items) { account in card(account).cardRow() }
        }
        .themedCards()
        .overlay(alignment: .center) {
            if list.hasLoaded && list.items.isEmpty {
                ContentUnavailableView("Noch keine Konten", systemImage: "building.columns",
                                       description: Text("Mit „Konto hinzufügen“ legst du das erste an."))
            }
        }
        .navigationTitle("Konten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Konto hinzufügen", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { AccountFormView { await list.load(using: app.apiClient) } }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }

    private func card(_ account: AccountInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                IconTile(systemName: account.icon)
                Spacer()
                Badge(text: account.archived ? "\(account.typeTitle) · archiviert" : account.typeTitle)
            }
            Text(account.name).font(.headline).foregroundStyle(Theme.text)
            Text(account.description?.isEmpty == false ? account.description! : "Keine Beschreibung")
                .font(.footnote).foregroundStyle(Theme.muted)
            VStack(alignment: .leading, spacing: 2) {
                Text("Aktueller Saldo").font(.caption).foregroundStyle(Theme.muted)
                MoneyText(text: Money.format(account.balance, code: account.currency), tone: account.balance < 0 ? .negative : .plain)
                    .font(.title.weight(.bold)).minimumScaleFactor(0.6).lineLimit(1)
            }
            .padding(.top, 6)
            HStack {
                Text("Anfangssaldo").foregroundStyle(Theme.muted)
                Spacer()
                MoneyText(text: Money.format(account.openingBalance, code: account.currency))
            }
            .font(.footnote)
            HStack {
                NavigationLink {
                    TransactionsList(initial: { var f = TransactionFilter(); f.account = account.id; return f }(), title: account.name)
                } label: { Label("Buchungen", systemImage: "list.bullet") }
                if !account.archived {
                    Spacer()
                    Button { archive(account) } label: { Label("Archivieren", systemImage: "archivebox") }
                        .buttonStyle(OutlineButtonStyle(tint: Theme.muted))
                }
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 6)
        .opacity(account.archived ? 0.6 : 1)
        .accessibilityElement(children: .contain)
    }

    private func archive(_ account: AccountInfo) {
        Task {
            try? await app.apiClient?.write("accounts/\(account.id)/archive", method: "POST")
            await list.load(using: app.apiClient)
        }
    }
}

/// Kategorien (Seite „Kategorien“ der Web-App): Karte mit Farbbalken, Symbol-Kachel, Verwendung und Farbwert.
struct CategoriesView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<CategoryInfo>(path: "categories")
    @State private var editing: CategoryInfo?
    @State private var adding = false

    var body: some View {
        List {
            PageHeader(eyebrow: "Organisation", title: "Kategorien",
                       subtitle: "Ordne deinen Buchungen Farben und leicht erkennbare Symbole zu.").plainRow()
            Button { adding = true } label: { Label("Kategorie anlegen", systemImage: "plus") }
                .buttonStyle(CompactPrimaryButtonStyle()).frame(maxWidth: .infinity, alignment: .leading).plainRow()
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            if list.hasLoaded {
                HStack {
                    SummaryChip(text: "\(list.items.filter { !$0.archived }.count) aktiv")
                    if list.items.contains(where: \.archived) { SummaryChip(text: "\(list.items.filter(\.archived).count) pausiert") }
                }.plainRow()
            }
            ForEach(list.items) { category in card(category).cardRow() }
        }
        .themedCards()
        .overlay {
            if list.hasLoaded && list.items.isEmpty {
                ContentUnavailableView("Noch keine Kategorien", systemImage: "tag",
                                       description: Text("Mit „Kategorie anlegen“ erstellst du die erste."))
            }
        }
        .navigationTitle("Kategorien")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Kategorie anlegen", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { CategoryFormView(existing: nil) { await list.load(using: app.apiClient) } }
        .sheet(item: $editing) { category in CategoryFormView(existing: category) { await list.load(using: app.apiClient) } }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }

    private func card(_ category: CategoryInfo) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(systemName: Choices.symbol(for: category.icon), tint: category.swatch, size: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(category.name).font(.headline).foregroundStyle(Theme.text)
                Text(category.kindTitle).font(.footnote).foregroundStyle(Theme.muted)
                HStack(spacing: 6) {
                    Circle().fill(category.swatch).frame(width: 14, height: 14).overlay(Circle().stroke(Theme.border, lineWidth: 1))
                    Text(category.color.uppercased()).font(.caption.monospaced()).foregroundStyle(Theme.muted)
                    Text("· \(category.uses) Buchungen").font(.caption).foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .combine)
                HStack(spacing: 8) {
                    Button { editing = category } label: { Label("Bearbeiten", systemImage: "pencil") }
                        .buttonStyle(OutlineButtonStyle(tint: Theme.accent))
                    Button { toggle(category) } label: {
                        Label(category.archived ? "Aktivieren" : "Pausieren", systemImage: category.archived ? "play.circle" : "pause.circle")
                    }
                    .buttonStyle(OutlineButtonStyle(tint: Theme.muted))
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
            if category.archived { Badge(text: "pausiert") }
        }
        .padding(.vertical, 6)
        .overlay(alignment: .leading) { Rectangle().fill(category.swatch).frame(width: 5).padding(.leading, -16) }
        .opacity(category.archived ? 0.75 : 1)
    }

    private func toggle(_ category: CategoryInfo) {
        Task {
            try? await app.apiClient?.write("categories/\(category.id)/toggle", method: "POST")
            await list.load(using: app.apiClient)
        }
    }
}
