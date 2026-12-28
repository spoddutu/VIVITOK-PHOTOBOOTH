import CryptoKit
import Foundation
import Security

/// Stores a salted SHA-256 hash of the kiosk admin PIN in the Keychain.
enum AdminPinStore {
    private static let service = "com.vivitok.PhotoBoothApp.adminPin"
    private static let account = "operator"
    private static let defaults = UserDefaults.standard
    private static let failuresKey = "adminPinFailures"
    private static let lockoutUntilKey = "adminPinLockoutUntil"

    static let maxAttempts = 5
    static let lockoutSeconds: TimeInterval = 30

    static func ensureDefaultPinInstalled() {
        guard loadHash() == nil else { return }
        try? storePIN(KioskSettings.defaultAdminPIN)
    }

    static func isLockedOut() -> Bool {
        let until = defaults.double(forKey: lockoutUntilKey)
        guard until > 0 else { return false }
        if Date().timeIntervalSince1970 < until {
            return true
        }
        defaults.removeObject(forKey: lockoutUntilKey)
        defaults.removeObject(forKey: failuresKey)
        return false
    }

    static func lockoutRemainingSeconds() -> Int {
        let until = defaults.double(forKey: lockoutUntilKey)
        let remaining = until - Date().timeIntervalSince1970
        return max(0, Int(ceil(remaining)))
    }

    static func verify(_ pin: String) -> Bool {
        if isLockedOut() { return false }
        guard let stored = loadHash() else { return false }
        let candidate = hash(pin)
        let match = secureCompare(candidate, stored)
        if match {
            defaults.removeObject(forKey: failuresKey)
            defaults.removeObject(forKey: lockoutUntilKey)
        } else {
            registerFailedAttempt()
        }
        return match
    }

    static func storePIN(_ pin: String) throws {
        guard pin.count >= 4, pin.allSatisfy(\.isNumber) else {
            throw AdminPinError.invalidPIN
        }
        let data = hash(pin)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw AdminPinError.keychainFailed(status)
        }
    }

    private static func registerFailedAttempt() {
        let failures = defaults.integer(forKey: failuresKey) + 1
        defaults.set(failures, forKey: failuresKey)
        if failures >= maxAttempts {
            defaults.set(Date().timeIntervalSince1970 + lockoutSeconds, forKey: lockoutUntilKey)
            defaults.set(0, forKey: failuresKey)
        }
    }

    private static func hash(_ pin: String) -> Data {
        let salted = "vivitok.\(pin).booth"
        let digest = SHA256.hash(data: Data(salted.utf8))
        return Data(digest)
    }

    private static func loadHash() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func secureCompare(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var diff: UInt8 = 0
        for i in 0 ..< lhs.count {
            diff |= lhs[i] ^ rhs[i]
        }
        return diff == 0
    }
}

enum AdminPinError: LocalizedError {
    case invalidPIN
    case keychainFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidPIN:
            return "PIN must be at least 4 digits."
        case .keychainFailed(let status):
            return "Keychain error (\(status))."
        }
    }
}