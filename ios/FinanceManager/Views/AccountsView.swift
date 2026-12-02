import SwiftUI

/// Konten mit Salden (Seite „Konten“ der Web-App).
struct AccountsView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<AccountInfo>(path: "accounts")
    @State private var adding = false

    var body: some View {
        List {
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            ForEach(list.items) { account in
                NavigationLink {
                    TransactionsList(initial: { var f = TransactionFilter(); f.account = account.id; return f }(), title: account.name)
                } label: {
                HStack(spacing: 12) {
                    Image(systemName: account.icon)
                        .frame(width: 40, height: 40)
                        .foregroundStyle(Theme.accent)
                        .background(Theme.subtle, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(account.name).foregroundStyle(Theme.text)
                        Text(account.archived ? "\(account.typeTitle) · archiviert" : account.typeTitle)
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    MoneyText(text: Money.format(account.balance, code: account.currency),
                              tone: account.balance < 0 ? .negative : .plain)
                }
                .opacity(account.archived ? 0.6 : 1)
                .accessibilityElement(children: .combine)
                }
                .swipeActions {
                    if !account.archived {
                        Button("Archivieren") {
                            Task {
                                try? await app.apiClient?.write("accounts/\(account.id)/archive", method: "POST")
                                await list.load(using: app.apiClient)
                            }
                        }.tint(Theme.negative)
                    }
                }
            }
        }
        .themedCards()
        .overlay {
            if list.hasLoaded && list.items.isEmpty {
                ContentUnavailableView("Keine Konten", systemImage: "building.columns")
            }
        }
        .navigationTitle("Konten")
        .toolbar { Button("Neues Konto", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { AccountFormView { await list.load(using: app.apiClient) } }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }
}

/// Kategorien (Seite „Kategorien“ der Web-App).
struct CategoriesView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<CategoryInfo>(path: "categories")
    @State private var editing: CategoryInfo?
    @State private var adding = false

    var body: some View {
        List {
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            ForEach(list.items) { category in
                HStack(spacing: 12) {
                    Circle().fill(category.swatch).frame(width: 14, height: 14)
                        .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(category.name).foregroundStyle(Theme.text)
                        Text(category.archived ? "\(category.kindTitle) · archiviert" : category.kindTitle)
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Text("\(category.uses)").monospacedDigit().foregroundStyle(Theme.muted)
                        .accessibilityLabel("\(category.uses) Buchungen")
                }
                .opacity(category.archived ? 0.6 : 1)
                .accessibilityElement(children: .combine)
                .contentShape(Rectangle())
                .onTapGesture { editing = category }
                .accessibilityAddTraits(.isButton)
                .swipeActions {
                    Button(category.archived ? "Aktivieren" : "Archivieren") {
                        Task {
                            try? await app.apiClient?.write("categories/\(category.id)/toggle", method: "POST")
                            await list.load(using: app.apiClient)
                        }
                    }.tint(category.archived ? Theme.accent : Theme.negative)
                }
            }
        }
        .themedCards()
        .overlay {
            if list.hasLoaded && list.items.isEmpty {
                ContentUnavailableView("Keine Kategorien", systemImage: "tag")
            }
        }
        .navigationTitle("Kategorien")
        .toolbar { Button("Neue Kategorie", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { CategoryFormView(existing: nil) { await list.load(using: app.apiClient) } }
        .sheet(item: $editing) { category in CategoryFormView(existing: category) { await list.load(using: app.apiClient) } }
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }
}
