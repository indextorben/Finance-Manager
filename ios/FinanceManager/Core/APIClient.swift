import Foundation

enum APIError: Error, LocalizedError {
    case unreachable(String)
    case unauthorized(String)
    case rejected(String)
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .unreachable(let message), .unauthorized(let message), .rejected(let message): message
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
        if components.port == nil && components.scheme == "http" { components.port = 8767 }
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

    func dashboard(_ filter: DashboardFilter) async throws -> DashboardData {
        var components = URLComponents()
        components.queryItems = filter.query
        return try decode(DashboardData.self, from: await send("dashboard?" + (components.percentEncodedQuery ?? "")))
    }

    func transactions(filter: TransactionFilter, page: Int) async throws -> TransactionPage {
        var components = URLComponents()
        components.queryItems = filter.query + [.init(name: "page", value: String(page))]
        return try decode(TransactionPage.self, from: await send("transactions?" + (components.percentEncodedQuery ?? "")))
    }

    /// Allgemeiner lesender Abruf für die einfachen Listenseiten.
    func get<T: Decodable & Sendable>(_ path: String, as type: T.Type) async throws -> T {
        try decode(type, from: await send(path))
    }

    /// Schreibender Aufruf (POST/PUT/DELETE). Die Antwort wird nicht ausgewertet; Fehler kommen als `APIError`.
    func write<Body: Encodable & Sendable>(_ path: String, method: String, body: Body? = nil) async throws {
        _ = try await send(path, method: method, body: body.map { try JSONEncoder().encode($0) })
    }

    func write(_ path: String, method: String) async throws {
        _ = try await send(path, method: method)
    }

    /// Lädt eine Datei (Beleg) per multipart/form-data hoch.
    func upload(_ path: String, file: Data, filename: String, mimeType: String, transactionId: String? = nil) async throws {
        let boundary = "fm-" + UUID().uuidString
        var body = Data()
        if let transactionId {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"transactionId\"\r\n\r\n\(transactionId)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\n".utf8))
        let safeName = filename.replacingOccurrences(of: "\"", with: "_").replacingOccurrences(of: "\r", with: "_").replacingOccurrences(of: "\n", with: "_")
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\n".utf8))
        body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(file)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        _ = try await send(path, method: "POST", body: body, contentType: "multipart/form-data; boundary=\(boundary)")
    }

    /// Sendet eine CSV-Datei an den Import; liefert den Bericht des Servers.
    func importCSV(_ text: String, filename: String) async throws -> ImportReport {
        var request = URLRequest(url: baseURL.appending(path: "api/v1/import-csv"))
        request.httpMethod = "POST"
        request.httpBody = Data(text.utf8)
        request.setValue("text/csv", forHTTPHeaderField: "Content-Type")
        request.setValue(filename.filter { !$0.isNewline }, forHTTPHeaderField: "X-Filename")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let data: Data, response: URLResponse
        do { (data, response) = try await Self.session.data(for: request) }
        catch { throw APIError.unreachable(Self.explain(error, url: baseURL)) }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) { return try decode(ImportReport.self, from: data) }
        let message = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
        if status == 401 { throw APIError.unauthorized(message ?? "Bitte neu anmelden.") }
        throw APIError.rejected(message ?? "Import abgelehnt (\(status)).")
    }

    /// Lädt rohe Daten (z. B. eine Beleg-Datei).
    func download(_ path: String) async throws -> Data {
        try await send(path)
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

    /// Sagt, woran die Verbindung gescheitert ist, statt nur „nicht erreichbar“.
    private static func explain(_ error: Error, url: URL) -> String {
        let target = "\(url.host() ?? "?"):\(url.port.map(String.init) ?? "Standardport")"
        return switch (error as? URLError)?.code {
        case .cannotConnectToHost: "Unter \(target) läuft kein Dienst. Ist „api“ auf dem Pi gestartet?"
        case .timedOut: "\(target) antwortet nicht. Besteht die Verbindung zum Heimnetz oder zu Tailscale?"
        case .cannotFindHost, .dnsLookupFailed: "Der Name \(url.host() ?? "?") wurde nicht gefunden."
        case .appTransportSecurityRequiresSecureConnection: "iOS erlaubt zu dieser Adresse nur HTTPS. Bitte die IP-Adresse eintragen."
        case .notConnectedToInternet: "Keine Netzwerkverbindung. Ist der Zugriff aufs lokale Netzwerk erlaubt?"
        default: "Der Raspberry Pi ist gerade nicht erreichbar."
        }
    }

    /// Baut die Adresse so, dass ein „?“ im Pfad als Abfrage-Trenner bleibt (`appending(path:)` würde es zu `%3F` kodieren).
    private func endpoint(_ path: String) -> URL {
        let parts = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        var components = URLComponents(url: baseURL.appending(path: "api/v1/" + String(parts[0])), resolvingAgainstBaseURL: false)
        if parts.count > 1, !parts[1].isEmpty { components?.percentEncodedQuery = String(parts[1]) }
        return components?.url ?? baseURL.appending(path: "api/v1/" + String(parts[0]))
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw APIError.rejected("Unerwartete Antwort. Ist das die richtige Adresse?") }
    }

    private func send(_ path: String, method: String = "GET", body: Data? = nil, contentType: String = "application/json") async throws -> Data {
        var request = URLRequest(url: endpoint(path))
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }

        let data: Data, response: URLResponse
        do { (data, response) = try await Self.session.data(for: request) }
        catch { throw APIError.unreachable(Self.explain(error, url: baseURL)) }

        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw APIError.unreachable("Keine gültige Antwort vom Raspberry Pi.") }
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
