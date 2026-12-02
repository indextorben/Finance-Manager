import Foundation
import Observation

@MainActor
@Observable
final class DashboardModel {
    var period = "month"
    private(set) var data: DashboardData?
    private(set) var error: String?
    private(set) var isLoading = false

    /// Reihenfolge der Auswahl wie in der Web-App (ohne „Benutzerdefiniert“).
    static let periodKeys = ["month", "lastMonth", "threeMonths", "sixMonths", "year", "lastYear"]

    func load(using client: APIClient?) async {
        guard let client else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            data = try await client.dashboard(period: period)
            error = nil
        } catch APIError.unauthorized(let message) {
            error = message
        } catch {
            self.error = error.localizedDescription
        }
    }
}
