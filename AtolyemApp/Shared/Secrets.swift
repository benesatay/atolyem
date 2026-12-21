import Foundation
import Security

enum Secrets {
    // Test hostu gerçek Anahtar Zinciri'ni okumaz veya değiştirmez.
    private static var isTesting: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["ATOLYEM_OFFLINE"] == "1" || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil || NSClassFromString("XCTestCase") != nil
        #else
        false
        #endif
    }
    private static let testLock = NSLock()
    private static var testValues: [String: String] = [:]
    /// Erişim kodları.
    static let service = "local.atolyem.printer"
    /// Eşlenen yazıcı sertifikalarının SHA-256 özetleri; değiştirilen özet bağlantıyı başka bir cihaza yöneltir.
    static let pinService = "local.atolyem.printer-pin"

    static func set(_ value: String, account: String, service: String = service) throws {
        if isTesting { testLock.lock(); defer { testLock.unlock() }; testValues[service + "/" + account] = value; return }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        let data = Data(value.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let result = SecItemAdd(item as CFDictionary, nil)
            guard result == errSecSuccess else { throw AppFailure(message: "Anahtar Zinciri’ne kaydedilemedi (\(result)). Cihazın kilidini açıp yeniden deneyin.") }
        } else if status != errSecSuccess {
            throw AppFailure(message: "Anahtar Zinciri güncellenemedi (\(status)). Cihazın kilidini açıp yeniden deneyin.")
        }
    }

    static func get(account: String, service: String = service) -> String? {
        if isTesting { testLock.lock(); defer { testLock.unlock() }; return testValues[service + "/" + account] }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String, service: String = service) {
        if isTesting { testLock.lock(); defer { testLock.unlock() }; testValues.removeValue(forKey: service + "/" + account); return }
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account] as CFDictionary)
    }
}
