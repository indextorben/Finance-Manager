import Foundation

/// Nutzdaten der schreibenden Aufrufe; Namen entsprechen `src/api/write-routes.js`.
struct TransactionUpdate: Encodable, Sendable {
    var type: EntryType
    var date: String
    var description: String
    var net: String
    var tax: String
    var status: String
    var scope: String
    var taxRelevant: Bool
    var accountId: String?
    var categoryId: String?
    var confirmDuplicate: Bool?
}

struct AccountCreate: Encodable, Sendable {
    var name: String
    var type: String
    var openingBalance: String
    var currency: String
    var description: String?
}

struct CategoryPayload: Encodable, Sendable {
    var name: String
    var kind: String
    var color: String
    var icon: String
}

struct RecurringPayload: Encodable, Sendable {
    var type: EntryType
    var description: String
    var amount: String
    var frequency: String
    var nextDate: String
    var accountId: String?
    var categoryId: String?
    var priceTemplate: Bool
}

struct MasterPayload: Encodable, Sendable {
    var name: String
    var company: String
    var email: String
    var phone: String
    var address: String
    var taxInfo: String
    var notes: String
    var description: String
    // Der Server erwartet snake_case-Namen der Tabellenspalten.
    enum CodingKeys: String, CodingKey {
        case name, company, email, phone, address, notes, description
        case taxInfo = "tax_info"
    }
}

struct InvoicePayload: Encodable, Sendable {
    var invoiceNumber: String
    var invoiceDate: String
    var dueDate: String?
    var net: String
    var tax: String
    var status: String
    var customerId: String?
    var notes: String?
}

struct ProfilePayload: Encodable, Sendable {
    var name: String
    var email: String
    var theme: String
    var currency: String
}

struct BudgetPayload: Encodable, Sendable {
    var amount: String
}

struct TaxSettingsPayload: Encodable, Sendable {
    var reservePercent: String
    var defaultTaxRate: String
}

struct ReceiptAssignPayload: Encodable, Sendable {
    var transactionId: String?
}

/// Auswahllisten, identisch zur Web-App (accounts.ejs, app.js `categoryIcons`).
enum Choices {
    static let accountTypes: [(key: String, title: String)] = [
        ("bank", "Bankkonto"), ("savings", "Rücklagenkonto"), ("credit_card", "Kreditkarte"),
        ("paypal", "PayPal"), ("cash", "Bargeld"), ("clearing", "Verrechnungskonto")]
    static let frequencies: [(key: String, title: String)] = [
        ("weekly", "Wöchentlich"), ("monthly", "Monatlich"), ("quarterly", "Vierteljährlich"), ("yearly", "Jährlich")]
    static let statuses: [(key: String, title: String)] = [
        ("paid", "Bezahlt"), ("open", "Offen"), ("overdue", "Überfällig"), ("draft", "Entwurf"), ("cancelled", "Storniert")]
    static let categoryKinds: [(key: String, title: String)] = [
        ("expense", "Ausgaben"), ("income", "Einnahmen"), ("both", "Einnahmen & Ausgaben")]
    static let categoryIcons: [(key: String, title: String)] = [
        ("tag", "Allgemein"), ("cart3", "Einkaufen"), ("basket2", "Lebensmittel"), ("house-door", "Wohnen"),
        ("lightning-charge", "Energie"), ("car-front", "Auto"), ("bus-front", "Mobilität"), ("fuel-pump", "Tanken"),
        ("heart-pulse", "Gesundheit"), ("film", "Freizeit"), ("controller", "Gaming"), ("phone", "Telefon"),
        ("wifi", "Internet"), ("bag", "Shopping"), ("cup-hot", "Restaurant"), ("airplane", "Reisen"),
        ("book", "Bildung"), ("shield-check", "Versicherung"), ("cash-stack", "Gehalt"),
        ("graph-up-arrow", "Investitionen"), ("gift", "Geschenke"), ("three-dots", "Sonstiges")]
    /// SF-Symbol zum Bootstrap-Symbolnamen der Web-App.
    static func symbol(for icon: String?) -> String {
        ["tag": "tag", "cart3": "cart", "basket2": "basket", "house-door": "house", "lightning-charge": "bolt",
         "car-front": "car", "bus-front": "bus", "fuel-pump": "fuelpump", "heart-pulse": "heart.text.square",
         "film": "film", "controller": "gamecontroller", "phone": "phone", "wifi": "wifi", "bag": "bag",
         "cup-hot": "cup.and.saucer", "airplane": "airplane", "book": "book", "shield-check": "checkmark.shield",
         "cash-stack": "banknote", "graph-up-arrow": "chart.line.uptrend.xyaxis", "gift": "gift",
         "three-dots": "ellipsis"][icon ?? ""] ?? "tag"
    }
    static let categoryColors = ["#2563eb", "#4f46e5", "#0891b2", "#16a34a", "#ca8a04", "#ea580c", "#dc2626", "#db2777", "#7c3aed", "#64748b"]
}

/// Layout für `PUT /api/v1/dashboard/layout`: Reihenfolge von oben nach unten, einspaltig.
struct DashboardLayoutPayload: Encodable, Sendable {
    struct Item: Encodable, Sendable { let id: String; let visible: Bool; let x: Int; let y: Int }
    let layout: [Item]
    init(widgets: [DashboardData.Widget]) {
        layout = widgets.enumerated().map { Item(id: $1.id, visible: $1.visible, x: 0, y: $0 * 8) }
    }
}
