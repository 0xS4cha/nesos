import Foundation
import Security

/// Where the keys and passwords of widgets are kept: the login keychain, never the preferences.
nonisolated protocol SecretStore: Sendable {
    func read(_ account: String) -> String?
    func write(_ secret: String?, for account: String)
}

nonisolated struct KeychainStore: SecretStore {
    var service = "app.nesos.widgets"

    private func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    func read(_ account: String) -> String? {
        var result: CFTypeRef?
        let search = query(account).merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func write(_ secret: String?, for account: String) {
        guard let secret, !secret.isEmpty else {
            SecItemDelete(query(account) as CFDictionary)
            return
        }
        let value = [kSecValueData: Data(secret.utf8)] as [CFString: Any]
        if SecItemUpdate(query(account) as CFDictionary, value as CFDictionary) == errSecItemNotFound {
            SecItemAdd(query(account).merging(value) { $1 } as CFDictionary, nil)
        }
    }
}
