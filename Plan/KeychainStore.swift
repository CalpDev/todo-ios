import Foundation
import Security
import WebKit
import WidgetKit

struct ServerCredentials: Codable, Equatable, Hashable {
    let serverURL: String
    let accessToken: String
}

enum KeychainError: Error {
    case saveFailed(OSStatus)
    case deleteFailed(OSStatus)
    case encodingFailed

    var message: String {
        switch self {
        case .saveFailed(let status):
            return "Bilgiler Anahtarlık'a kaydedilemedi (kod: \(status))."
        case .deleteFailed(let status):
            return "Bilgiler Anahtarlık'tan silinemedi (kod: \(status))."
        case .encodingFailed:
            return "Bilgiler kodlanamadı."
        }
    }
}

enum KeychainStore {
    private static let service = "com.planapp.plan.credentials"
    private static let account = "primary"

    static func load() -> ServerCredentials? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let decoded = try? JSONDecoder().decode(ServerCredentials.self, from: data),
              let normalizedURL = try? PlanAPI.normalizeBaseURL(decoded.serverURL),
              !decoded.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        return ServerCredentials(
            serverURL: normalizedURL,
            accessToken: decoded.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    static func save(_ credentials: ServerCredentials) throws {
        guard let data = try? JSONEncoder().encode(credentials) else {
            throw KeychainError.encodingFailed
        }

        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let deleteStatus = SecItemDelete(deleteQuery as CFDictionary)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            throw KeychainError.deleteFailed(deleteStatus)
        }

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data
        ]
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainError.saveFailed(addStatus)
        }
    }

    static func delete() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.deleteFailed(status)
        }
    }
}

@MainActor
final class CredentialsStore: ObservableObject {
    @Published private(set) var credentials: ServerCredentials?

    init() {
        self.credentials = KeychainStore.load()
    }

    func verifyAndSave(serverURL: String, accessToken: String) async throws {
        let previousURL = credentials?.serverURL
        let cleanToken = accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedURL = try await PlanAPI.verifySettings(serverURL: serverURL, token: cleanToken)
        let updated = ServerCredentials(serverURL: normalizedURL, accessToken: cleanToken)
        try KeychainStore.save(updated)

        if let prev = previousURL, prev != normalizedURL {
            await clearWebData()
        }

        self.credentials = updated
        WidgetCenter.shared.reloadAllTimelines()
    }

    func clearCredentials() async throws {
        try KeychainStore.delete()
        await clearWebData()
        self.credentials = nil
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func clearWebData() async {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            store.removeData(ofTypes: types, modifiedSince: .distantPast) {
                continuation.resume()
            }
        }
    }
}
