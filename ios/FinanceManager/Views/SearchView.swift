import SwiftUI

/// Globale Suche wie das Suchfeld der Web-App: Buchungen, Rechnungen, Kunden, Lieferanten und Projekte.
struct SearchView: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var results: [Hit] = []
    @State private var error: String?
    @State private var searched = false

    struct Hit: Decodable, Identifiable, Sendable {
        let id: String
        let type: String
        let label: String
    }

    private func icon(_ type: String) -> String {
        ["Transaktion": "arrow.left.arrow.right", "Rechnung": "doc.text", "Kunde": "person.2",
         "Lieferant": "shippingbox", "Projekt": "folder"][type] ?? "magnifyingglass"
    }

    var body: some View {
        List {
            PageHeader(eyebrow: nil, title: "Suche", subtitle: "Buchungen, Rechnungen, Kunden, Lieferanten und Projekte.").plainRow()
            if let error { Label(error, systemImage: "wifi.exclamationmark").foregroundStyle(Theme.muted).plainRow() }
            ForEach(results) { hit in
                HStack(spacing: 12) {
                    IconTile(systemName: icon(hit.type), size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hit.label).foregroundStyle(Theme.text)
                        Badge(text: hit.type)
                    }
                }
                .accessibilityElement(children: .combine)
                .cardRow()
            }
            if searched && results.isEmpty && error == nil {
                ContentUnavailableView.search(text: query).plainRow()
            }
        }
        .themedCards()
        .navigationTitle("Suche")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Suchen…")
        .task(id: query) {
            let term = query.trimmingCharacters(in: .whitespaces)
            guard !term.isEmpty else { results = []; searched = false; return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let client = app.apiClient else { return }
            do {
                results = try await client.get("search?q=" + (term.addingPercentEncoding(withAllowedCharacters: .urlQueryValueAllowed) ?? ""), as: [Hit].self)
                error = nil
            } catch { self.error = error.localizedDescription }
            searched = true
        }
    }
}

private extension CharacterSet {
    /// Wie `urlQueryAllowed`, aber ohne `&`, `+` und `=`, die als Trenner wirken würden.
    static let urlQueryValueAllowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&+=#")
        return set
    }()
}
