import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class AppModel {
    private(set) var token = TokenStore.read()
    private(set) var data = LocalFile.load(Bootstrap.self, name: "bootstrap")
    private(set) var outbox = LocalFile.load([PendingEntry].self, name: "outbox") ?? []
    private(set) var isSyncing = false
    var notice: String?

    var serverAddress = UserDefaults.standard.string(forKey: "serverAddress") ?? "" {
        didSet { UserDefaults.standard.set(serverAddress, forKey: "serverAddress") }
    }

    var isSignedIn: Bool { token != nil }

    var apiClient: APIClient? { client }

    private var client: APIClient? {
        APIClient.serverURL(from: serverAddress).map { APIClient(baseURL: $0, token: token) }
    }

    func signIn(server: String, user: String, password: String) async throws {
        guard let url = APIClient.serverURL(from: server) else {
            throw APIError.rejected("Die Serveradresse ist ungültig.")
        }
        let reply = try await APIClient(baseURL: url).login(user: user, password: password, device: UIDevice.current.name)
        try TokenStore.save(reply.token)
        serverAddress = server
        token = reply.token
        await refresh()
    }

    func signOut() async {
        try? await client?.logout()
        dropToken()
        data = nil
        outbox = []
        LocalFile.remove(name: "bootstrap")
        LocalFile.remove(name: "outbox")
    }

    /// Speichert sofort auf dem Gerät; gesendet wird im Anschluss.
    func add(_ payload: PendingEntry.Payload) throws {
        let updated = outbox + [PendingEntry(payload: payload)]
        try LocalFile.save(updated, name: "outbox")
        outbox = updated
    }

    func refresh() async {
        await sync()
        guard let client, token != nil else { return }
        do {
            let fresh = try await client.bootstrap()
            data = fresh
            try? LocalFile.save(fresh, name: "bootstrap")
            notice = nil
        } catch APIError.unauthorized {
            dropToken()
        } catch {
            notice = error.localizedDescription
        }
    }

    func sync() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        while let client, token != nil, let entry = outbox.first(where: { $0.failure == nil }) {
            do {
                try await client.create(entry.payload)
                outbox.removeAll { $0.id == entry.id }
                persistOutbox()
            } catch {
                let apiError = error as? APIError ?? .unreachable(error.localizedDescription)
                guard let index = outbox.firstIndex(where: { $0.id == entry.id }) else { continue }
                outbox[index].attempts += 1
                let decision = SyncPolicy.decide(after: apiError, attempts: outbox[index].attempts)
                if decision == .markFailed { outbox[index].failure = apiError.localizedDescription }
                persistOutbox()
                switch decision {
                case .markFailed: continue
                case .askLogin: dropToken(); return
                case .retryLater: return
                }
            }
        }
    }

    func retry(_ entry: PendingEntry) async {
        guard let index = outbox.firstIndex(where: { $0.id == entry.id }) else { return }
        outbox[index].failure = nil
        outbox[index].attempts = 0
        persistOutbox()
        await refresh()
    }

    func discard(_ entry: PendingEntry) {
        outbox.removeAll { $0.id == entry.id }
        persistOutbox()
    }

    func delete(_ transaction: RecentTransaction) async {
        do {
            try await client?.delete(transaction: transaction.id)
            await refresh()
        } catch APIError.unauthorized {
            dropToken()
        } catch {
            notice = error.localizedDescription
        }
    }

    private func dropToken() {
        TokenStore.delete()
        token = nil
    }

    private func persistOutbox() {
        do { try LocalFile.save(outbox, name: "outbox") }
        catch { notice = "Warteschlange konnte nicht gespeichert werden." }
    }
}
