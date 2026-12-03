import Foundation

/// Antwort von `GET /api/v1/dashboard` (gleiche Zahlen wie die Web-Seite „Finanzübersicht“).
/// Alles, was der Server weglassen kann, ist optional, damit eine kleine Abweichung nicht die ganze Seite sperrt.
struct DashboardData: Decodable, Sendable {
    struct Period: Decodable, Sendable {
        let key: String
        let label: String
        let start: String
        let end: String
    }
    struct Totals: Decodable, Sendable {
        let income: Double
        let expense: Double
        let receivables: Double?
    }
    struct Bucket: Decodable, Identifiable, Sendable {
        let start: String
        let label: String
        let income: Double
        let expense: Double
        let net: Double
        let balance: Double
        var id: String { start }
    }
    struct Series: Decodable, Sendable {
        let grouping: String
        let current: [Bucket]
    }
    struct CategoryShare: Decodable, Identifiable, Sendable {
        let name: String
        let amount: Double
        let share: Double
        var id: String { name }
    }
    /// Ein Bereich des Dashboards (Reihenfolge und Sichtbarkeit wie in der Web-App gespeichert).
    struct Widget: Decodable, Identifiable, Sendable, Equatable {
        let id: String
        let title: String
        var visible: Bool
        let x: Int?
        let y: Int?
    }
    struct Comparison: Decodable, Sendable {
        let text: String
        let tone: String
    }
    struct Comparisons: Decodable, Sendable {
        let income: Comparison
        let expense: Comparison
        let cashflow: Comparison
        let savings: Comparison
    }
    struct Forecast: Decodable, Sendable {
        let available: Bool
        let end: String
        let income: Double
        let expense: Double
        let balance: Double
        let count: Int
    }
    struct Budget: Decodable, Sendable {
        let amount: Double
        let spent: Double
        let remaining: Double
        let progress: Double
    }
    struct Insight: Decodable, Identifiable, Sendable {
        let text: String
        var id: String { text }
    }
    struct Payment: Decodable, Identifiable, Sendable {
        let description: String
        let date: String
        let amount: Double
        let account: String?
        var id: String { date + description + String(amount) }
        enum CodingKeys: String, CodingKey { case description, date, amount, account }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            description = try c.decode(String.self, forKey: .description)
            date = try c.decode(String.self, forKey: .date)
            account = try c.decodeIfPresent(String.self, forKey: .account)
            // Beträge geplanter Zahlungen kommen teils als Text („12.50“) aus PostgreSQL.
            if let number = try? c.decode(Double.self, forKey: .amount) { amount = number }
            else { amount = Double(try c.decode(String.self, forKey: .amount)) ?? 0 }
        }
    }
    struct Recent: Decodable, Identifiable, Sendable {
        let id: String
        let date: String
        let type: EntryType
        let description: String
        let category: String?
        let account: String?
        let grossAmount: Double
        enum CodingKeys: String, CodingKey {
            case id, date, type, description, category, account
            case grossAmount = "gross_amount"
        }
    }
    struct AccountBalance: Decodable, Identifiable, Sendable {
        let id: String
        let name: String
        let balance: Double
        enum CodingKeys: String, CodingKey { case id, name, balance }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            name = try c.decode(String.self, forKey: .name)
            // Salden kommen aus PostgreSQL als Text („839.50“).
            if let number = try? c.decode(Double.self, forKey: .balance) { balance = number }
            else { balance = Double(try c.decode(String.self, forKey: .balance)) ?? 0 }
        }
    }

    let period: Period
    let currencyCode: String
    let totals: Totals
    let balance: Double
    let wealthChange: Double
    let reserve: Double?
    let available: Double?
    let wealthPercent: Double?
    let cashflow: Double
    let savingsRate: Double?
    let series: Series
    let categories: [CategoryShare]
    let comparisons: Comparisons
    let forecast: Forecast
    let monthlyBudget: Budget?
    let insights: [Insight]
    let upcoming: [Payment]
    let recent: [Recent]
    let accounts: [AccountBalance]
    let periods: [String: String]
    let layout: [Widget]?
    let currencies: [String]
}

/// Filter der Finanzübersicht (gleiche Namen wie in der Web-App).
struct DashboardFilter: Equatable, Sendable {
    var period = "month"
    var start = Date.now
    var end = Date.now
    var account: String?
    var currency: String?

    var query: [URLQueryItem] {
        var items = [URLQueryItem(name: "period", value: period)]
        if period == "custom" {
            items.append(.init(name: "start", value: Day.wireFormat(start)))
            items.append(.init(name: "end", value: Day.wireFormat(end)))
        }
        if let account { items.append(.init(name: "account", value: account)) }
        if let currency { items.append(.init(name: "currency", value: currency)) }
        return items
    }
}

extension Money {
    /// Darstellung einer Zahl vom Server in der Währung des Dashboards.
    static func format(_ value: Double, code: String) -> String {
        value.formatted(.currency(code: code).locale(Locale(identifier: "de_DE")))
    }
}

extension DashboardData {
    /// Sichtbare Bereiche in der Reihenfolge des gespeicherten Layouts (oben nach unten, links nach rechts).
    static let defaultWidgets: [Widget] = [
        ("finance", "Cashflow"), ("categories", "Ausgaben"), ("status", "Monatsstatus"), ("forecast", "Prognose Monatsende"),
        ("upcoming", "Kommende Zahlungen"), ("recent", "Letzte Transaktionen"), ("insights", "Finanzielle Insights"), ("accounts", "Konten"),
    ].map { Widget(id: $0.0, title: $0.1, visible: true, x: nil, y: nil) }

    var orderedWidgets: [Widget] {
        guard let layout, !layout.isEmpty else { return Self.defaultWidgets }
        return layout.enumerated().sorted {
            ($0.element.y ?? 0, $0.element.x ?? 0, $0.offset) < ($1.element.y ?? 0, $1.element.x ?? 0, $1.offset)
        }.map(\.element)
    }
}
