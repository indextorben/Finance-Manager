import SwiftUI

/// Konten mit Salden (Seite „Konten“ der Web-App).
struct AccountsView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<AccountInfo>(path: "accounts")

    var body: some View {
        List {
            if let error = list.error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted) }
            ForEach(list.items) { account in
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
        }
        .themedList()
        .overlay {
            if list.hasLoaded && list.items.isEmpty {
                ContentUnavailableView("Keine Konten", systemImage: "building.columns")
            }
        }
        .navigationTitle("Konten")
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }
}

/// Kategorien (Seite „Kategorien“ der Web-App).
struct CategoriesView: View {
    @Environment(AppModel.self) private var app
    @State private var list = RemoteList<CategoryInfo>(path: "categories")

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
            }
        }
        .themedList()
        .overlay {
            if list.hasLoaded && list.items.isEmpty {
                ContentUnavailableView("Keine Kategorien", systemImage: "tag")
            }
        }
        .navigationTitle("Kategorien")
        .refreshable { await list.load(using: app.apiClient) }
        .task { await list.load(using: app.apiClient) }
    }
}
