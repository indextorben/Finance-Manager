import Foundation

struct RecurringInfo: Decodable, Identifiable, Sendable {
    let id: String
    let type: EntryType
    let description: String
    let amount: Double
    let frequency: String
    let nextDate: String
    let active: Bool
    let account: String?
    let category: String?
    let accountId: String?
    let categoryId: String?
    let priceTemplate: Bool?
    let currency: String?
    enum CodingKeys: String, CodingKey {
        case id, type, description, amount, frequency, active, account, category
        case accountId = "account_id", categoryId = "category_id", priceTemplate = "price_template", currency
        case nextDate = "next_date"
    }
    /// Bezeichnungen wie in recurring.ejs.
    var frequencyTitle: String {
        ["weekly": "Wöchentlich", "monthly": "Monatlich", "quarterly": "Vierteljährlich", "yearly": "Jährlich"][frequency] ?? frequency
    }
}

struct InvoiceInfo: Decodable, Identifiable, Sendable {
    let id: String
    let invoiceNumber: String
    let invoiceDate: String
    let dueDate: String?
    let status: String
    let gross: Double
    let customer: String?
    let currency: String?
    enum CodingKeys: String, CodingKey {
        case id, status, gross, customer, currency
        case invoiceNumber = "invoice_number", invoiceDate = "invoice_date", dueDate = "due_date"
    }
    var statusTitle: String { ServerTransactionStatus.title(status) }
}

struct ReceiptInfo: Decodable, Identifiable, Sendable {
    let id: String
    let originalName: String
    let mimeType: String?
    let sizeBytes: Double?
    let created: String
    let transactionDescription: String?
    enum CodingKeys: String, CodingKey {
        case id, created
        case originalName = "original_name", mimeType = "mime_type", sizeBytes = "size_bytes"
        case transactionDescription = "transaction_description"
    }
}

struct TaxOverview: Decodable, Sendable {
    struct Month: Decodable, Identifiable, Sendable {
        let month: String
        let outputTax: Double?
        let inputTax: Double?
        var id: String { month }
        var difference: Double { (outputTax ?? 0) - (inputTax ?? 0) }
        enum CodingKeys: String, CodingKey {
            case month
            case outputTax = "output_tax", inputTax = "input_tax"
        }
    }
    struct Settings: Decodable, Sendable {
        let reservePercent: Double?
        let defaultTaxRate: Double?
        enum CodingKeys: String, CodingKey {
            case reservePercent = "reserve_percent", defaultTaxRate = "default_tax_rate"
        }
    }
    let months: [Month]
    let settings: Settings?
    let currency: String?
}
