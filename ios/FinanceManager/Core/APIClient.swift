import Foundation

enum APIError: Error, LocalizedError {
    case unreachable
    case unauthorized(String)
    case rejected(String)
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .unreachable: "Der Raspberry Pi ist gerade nicht erreichbar."
        case .unauthorized(let message), .rejected(let message): message
        case .server(let code): "Serverfehler (\(code))."
        }
    }
}

struct APIClient: Sendable {
    let baseURL: URL
    var token: String?

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        return URLSession(configuration: configuration)
    }()

    /// Macht aus Eingaben wie „raspberrypi.local“ eine vollständige Adresse mit API-Port.
    static func serverURL(from input: String) -> URL? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let hasScheme = text.contains("://")
        if !hasScheme { text = "http://" + text }
        guard var components = URLComponents(string: text),
              ["http", "https"].contains(components.scheme),
              components.host?.isEmpty == false else { return nil }
        if components.port == nil && components.scheme == "http" { components.port = 3001 }
        components.path = ""
        components.query = nil
        return components.url
    }

    func login(user: String, password: String, device: String) async throws -> (token: String, name: String) {
        struct Reply: Decodable { let token: String; let name: String }
        let body = ["login": user, "password": password, "device": device]
        let data = try await send("login", method: "POST", body: JSONEncoder().encode(body))
        let reply = try decode(Reply.self, from: data)
        return (reply.token, reply.name)
    }

    func bootstrap() async throws -> Bootstrap {
        try decode(Bootstrap.self, from: await send("bootstrap"))
    }

    func create(_ payload: PendingEntry.Payload) async throws {
        _ = try await send("transactions", method: "POST", body: JSONEncoder().encode(payload))
    }

    func delete(transaction id: String) async throws {
        _ = try await send("transactions/\(id)", method: "DELETE")
    }

    func logout() async throws {
        _ = try await send("logout", method: "POST")
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw APIError.rejected("Unerwartete Antwort. Ist das die richtige Adresse?") }
    }

    private func send(_ path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: "api/v1/\(path)"))
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }

        let data: Data, response: URLResponse
        do { (data, response) = try await Self.session.data(for: request) }
        catch { throw APIError.unreachable }

        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw APIError.unreachable }
        if (200..<300).contains(status) { return data }
        let message = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
        switch status {
        case 401: throw APIError.unauthorized(message ?? "Bitte neu anmelden.")
        case 400..<500 where status != 429: throw APIError.rejected(message ?? "Anfrage abgelehnt (\(status)).")
        // 429 (zu viele Anfragen) ist vorübergehend und zählt deshalb wie ein Serverfehler.
        default: throw APIError.server(status)
        }
    }
}
