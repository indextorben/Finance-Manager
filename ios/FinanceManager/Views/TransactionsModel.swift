import Foundation
import Observation

@MainActor
@Observable
final class TransactionsModel {
    var filter = TransactionFilter()
    private(set) var rows: [ServerTransaction] = []
    private(set) var total = 0
    private(set) var error: String?
    private(set) var isLoading = false
    private var page = 0
    private var pages = 1
    private var generation = 0

    var canLoadMore: Bool { page < pages }

    /// Lädt die erste Seite neu (Filter oder Suche geändert, Aktualisieren).
    func reload(using client: APIClient?) async {
        generation += 1
        page = 0
        pages = 1
        await loadNext(using: client, replace: true)
    }

    func loadNext(using client: APIClient?) async { await loadNext(using: client, replace: false) }

    private func loadNext(using client: APIClient?, replace: Bool) async {
        guard let client, canLoadMore || replace else { return }
        let mine = generation
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await client.transactions(filter: filter, page: page + 1)
            // Eine neuere Anfrage (anderer Filter) hat Vorrang.
            guard mine == generation else { return }
            rows = replace ? result.rows : rows + result.rows
            total = result.total
            page = result.page
            pages = result.pages
            error = nil
        } catch {
            guard mine == generation else { return }
            self.error = error.localizedDescription
        }
    }
}
