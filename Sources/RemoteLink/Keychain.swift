import Foundation
import Security

/// Keeps the keys of paired devices out of plain files.
public enum Keychain {
    private static func entry(_ name: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "Air Pointer remote", kSecAttrAccount: name]
    }

    public static func read(_ name: String) -> Data? {
        var found: CFTypeRef?
        let ask = entry(name).merging([kSecReturnData: true]) { $1 }
        return SecItemCopyMatching(ask as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
    }

    public static func write(_ data: Data?, _ name: String) {
        SecItemDelete(entry(name) as CFDictionary)
        guard let data else { return }
        SecItemAdd(entry(name).merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary, nil)
    }
}
