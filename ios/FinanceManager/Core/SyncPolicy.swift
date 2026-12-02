/// Was passiert mit einer wartenden Buchung, wenn das Senden scheitert?
enum SyncDecision: Sendable {
    /// In der Warteschlange lassen und das Senden für jetzt abbrechen.
    case retryLater
    /// In der Warteschlange lassen und zur Anmeldung wechseln.
    case askLogin
    /// Als fehlerhaft markieren (bleibt sichtbar) und mit der nächsten weitermachen.
    case markFailed
}

enum SyncPolicy {
    /// - Parameter attempts: bisherige Fehlversuche dieser Buchung, den aktuellen mitgezählt.
    static func decide(after error: APIError, attempts: Int) -> SyncDecision {
        switch error {
        // Unverändert erneut senden hilft nicht, und die Buchungen dahinter sollen durchkommen.
        case .rejected: .markFailed
        case .unauthorized: .askLogin
        // Vorübergehend: ohne Obergrenze, damit nichts allein durch langes Unterwegssein scheitert.
        case .unreachable, .server: .retryLater
        }
    }
}
