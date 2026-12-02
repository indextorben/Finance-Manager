import Foundation

enum EntryType: String, Codable, CaseIterable, Identifiable, Sendable {
    case expense, income
    var id: Self { self }
    var title: String { self == .expense ? "Ausgabe" : "Einnahme" }
}

struct Account: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
}

struct EntryCategory: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let kind: String
    func fits(_ type: EntryType) -> Bool { kind == "both" || kind == type.rawValue }
}

struct Suggestion: Codable, Hashable, Sendable {
    let description: String
    let categoryId: String?
    let amount: String?
}

struct RecentTransaction: Codable, Identifiable, Sendable {
    let id: String
    let type: EntryType
    let date: String
    let description: String
    let amount: String
    let category: String?
}

struct Bootstrap: Codable, Sendable {
    struct Suggestions: Codable, Sendable {
        var income: [Suggestion]
        var expense: [Suggestion]
        subscript(type: EntryType) -> [Suggestion] { type == .income ? income : expense }
    }
    struct Month: Codable, Sendable {
        var income: String
        var expense: String
    }
    var accounts: [Account]
    var categories: [EntryCategory]
    var suggestions: Suggestions
    var recent: [RecentTransaction]
    var month: Month
}

/// Eine auf dem iPhone erfasste Buchung, die noch nicht beim Server angekommen ist.
/// Die ID entsteht hier, damit erneutes Senden nie eine zweite Buchung erzeugt.
struct PendingEntry: Codable, Identifiable, Sendable {
    struct Payload: Codable, Sendable {
        let id: String
        let type: EntryType
        let amount: String
        let description: String
        let date: String
        let accountId: String?
        let categoryId: String?
    }
    let payload: Payload
    var attempts = 0
    /// Gesetzt, wenn die Buchung nicht automatisch erneut gesendet wird.
    var failure: String?
    var id: String { payload.id }
}

/// Beträge werden in Cent gerechnet, nie als Fließkommazahl.
enum Money {
    static func cents(from input: String) -> Int? {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard text.wholeMatch(of: /\d{1,9}([.,]\d{0,2})?/) != nil else { return nil }
        let parts = text.split(whereSeparator: { $0 == "," || $0 == "." })
        guard let euros = Int(parts[0]) else { return nil }
        let fraction = parts.count > 1 ? String(parts[1]).padding(toLength: 2, withPad: "0", startingAt: 0) : "00"
        let total = euros * 100 + (Int(fraction) ?? 0)
        return total > 0 ? total : nil
    }

    static func wireFormat(cents: Int) -> String {
        "\(cents / 100)." + String(format: "%02d", cents % 100)
    }

    static func display(_ wire: String) -> String {
        let value = Decimal(string: wire, locale: Locale(identifier: "en_US_POSIX")) ?? 0
        return value.formatted(.currency(code: "EUR").locale(Locale(identifier: "de_DE")))
    }
}

enum Day {
    private static var style: Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
    }
    static func wireFormat(_ date: Date) -> String { date.formatted(style) }
    static func date(from wire: String) -> Date? { try? style.parse(wire) }
    static func display(_ wire: String) -> String {
        guard let date = try? style.parse(wire) else { return wire }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_DE")))
    }
}
