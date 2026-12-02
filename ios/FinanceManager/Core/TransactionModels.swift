import Foundation

/// Eine Buchung aus `GET /api/v1/transactions` (Liste und Detail).
struct ServerTransaction: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let type: EntryType
    let date: String
    let paymentDate: String?
    let description: String
    let merchant: String?
    let reference: String?
    let notes: String?
    let invoiceNumber: String?
    let net: Double
    let tax: Double
    let gross: Double
    let status: String
    let scope: String
    let taxRelevant: Bool
    let account: String?
    let currency: String?
    let category: String?
    let accountId: String?
    let categoryId: String?

    enum CodingKeys: String, CodingKey {
        case accountId = "account_id", categoryId = "category_id"
        case id, type, date, description, merchant, reference, notes, net, tax, gross, status, scope, account, currency, category
        case paymentDate = "payment_date", invoiceNumber = "invoice_number", taxRelevant = "tax_relevant"
    }

    /// Bezeichnungen wie in der Web-App.
    var statusTitle: String {
        ["paid": "Bezahlt", "open": "Offen", "overdue": "Überfällig", "draft": "Entwurf", "cancelled": "Storniert"][status] ?? status
    }
    var scopeTitle: String { scope == "business" ? "Geschäftlich" : "Privat" }
}

struct TransactionPage: Decodable, Sendable {
    let rows: [ServerTransaction]
    let total: Int
    let page: Int
    let pages: Int
}

struct TransactionFilter: Equatable, Sendable {
    var type: EntryType?
    var status: String?
    var search = ""

    var query: [URLQueryItem] {
        var items: [URLQueryItem] = []
        if let type { items.append(.init(name: "type", value: type.rawValue)) }
        if let status { items.append(.init(name: "status", value: status)) }
        let trimmed = search.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { items.append(.init(name: "q", value: trimmed)) }
        return items
    }
}
