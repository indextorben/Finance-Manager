import Foundation

struct AuditEntry: Decodable, Identifiable, Sendable {
    let id: String
    let created: String
    let userName: String?
    let action: String
    let entityType: String?
    let ip: String?
    enum CodingKeys: String, CodingKey {
        case id, created, action, ip
        case userName = "user_name", entityType = "entity_type"
    }
    /// Datum und Uhrzeit aus „2026-12-02T22:28:18“ (Serverzeit als lokale Zeit angezeigt).
    var when: String {
        let parts = created.split(separator: "T")
        guard parts.count == 2 else { return created }
        return Day.display(String(parts[0])) + ", " + parts[1].prefix(5)
    }
}

struct UserInfo: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let username: String
    let email: String
    let role: String
    let active: Bool
    let created: String
}

struct AccountProfile: Decodable, Sendable {
    let id: String
    let username: String
    let email: String
    let name: String
    let role: String
    let theme: String
    let currency: String
    var isAdmin: Bool { role == "ADMIN" }
    var themeTitle: String { ["system": "System", "light": "Hell", "dark": "Dunkel"][theme] ?? theme }
}

struct UpdateStatus: Decodable, Sendable {
    let status: String
    let repo: String?
    let branch: String?
    let checkedAt: String?
    let currentCommit: String?
    let latestCommit: String?
    let latestMessage: String?
    let error: String?
    /// Bezeichnungen wie in updates.ejs.
    var title: String {
        ["idle": "Noch nicht geprüft", "checking": "Prüfung läuft", "current": "Aktuell", "available": "Update verfügbar",
         "unknown": "Version unbekannt", "error": "Prüfung fehlgeschlagen"][status] ?? status
    }
}

/// Eintrag der Stammdaten (Kunden, Lieferanten, Projekte).
struct MasterItem: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let company: String?
    let email: String?
    let phone: String?
    let description: String?
    let archived: Bool?
    var detail: String { [company, email, phone, description].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }
}

struct ImportInfo: Decodable, Identifiable, Sendable {
    let id: String
    let filename: String?
    let status: String
    let created: String
}

struct ImportReport: Decodable, Sendable {
    struct RowError: Decodable, Identifiable, Sendable {
        let row: Int
        let error: String
        var id: Int { row }
    }
    let imported: Int
    let duplicates: Int
    let errors: [RowError]
    let errorCount: Int
}
