import Foundation
import SwiftUI
import Observation

/// Lädt eine einfache Liste vom Server; für alle Seiten, die nur anzeigen.
@MainActor
@Observable
final class RemoteList<Item: Decodable & Sendable> {
    private(set) var items: [Item] = []
    private(set) var error: String?
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    let path: String

    init(path: String) { self.path = path }

    func load(using client: APIClient?, path override: String? = nil) async {
        guard let client else { return }
        let target = override ?? self.path
        isLoading = true
        defer { isLoading = false }
        do {
            items = try await client.get(target, as: [Item].self)
            error = nil
            hasLoaded = true
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct AccountInfo: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let type: String
    let description: String?
    let currency: String
    let archived: Bool
    let openingBalance: Double
    let balance: Double

    /// Bezeichnungen wie `labels` in accounts.ejs.
    var typeTitle: String {
        ["bank": "Bankkonto", "cash": "Bargeld", "paypal": "PayPal", "credit_card": "Kreditkarte",
         "savings": "Rücklagenkonto", "clearing": "Verrechnungskonto"][type] ?? type
    }
    var icon: String {
        switch type {
        case "cash": "banknote"
        case "credit_card": "creditcard"
        case "paypal": "wallet.pass"
        default: "building.columns"
        }
    }
}

struct CategoryInfo: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let kind: String
    let color: String
    let icon: String?
    let archived: Bool
    let uses: Int

    var kindTitle: String {
        ["income": "Einnahmen", "expense": "Ausgaben", "both": "Einnahmen & Ausgaben"][kind] ?? kind
    }
    /// Farbe der Kategorie; der Server liefert immer einen gültigen Hex-Wert.
    var swatch: Color {
        UInt32(color.dropFirst(), radix: 16).map { Color(hex: $0) } ?? Theme.muted
    }
}
