import Foundation
import Security

/// Das Zugangs-Token liegt ausschließlich im Schlüsselbund.
enum TokenStore {
    private static var identity: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "com.indextorben.financemanager",
            kSecAttrAccount: "api-token",
        ]
    }

    static func read() -> String? {
        var query = identity
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) throws {
        let value: [CFString: Any] = [
            kSecValueData: Data(token.utf8),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemAdd(identity.merging(value) { $1 } as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(identity as CFDictionary, value as CFDictionary)
        }
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func delete() {
        let status = SecItemDelete(identity as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            print("Schlüsselbund: Löschen fehlgeschlagen (\(status))")
        }
    }
}

/// Warteschlange und letzter Serverstand als verschlüsselte JSON-Dateien auf dem Gerät.
enum LocalFile {
    private static func url(_ name: String) -> URL {
        URL.applicationSupportDirectory.appending(path: "\(name).json")
    }

    static func load<T: Decodable>(_ type: T.Type, name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, name: String) throws {
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func remove(name: String) {
        try? FileManager.default.removeItem(at: url(name))
    }
}
