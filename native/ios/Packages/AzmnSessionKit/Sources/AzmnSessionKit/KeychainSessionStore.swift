import Foundation
import Security

/// The session on disk: one Keychain item, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
///
/// That accessibility is the point: the tokens are unreadable while the device is locked, are never included in an
/// iCloud or iTunes backup, and do not migrate to a new device. The installation id is *not* a secret (it identifies the
/// installation, is sent on every auth call, and must survive a Keychain reset), so it lives in UserDefaults.
public final class KeychainSessionStore: SessionStore, @unchecked Sendable {
    private let service: String
    private let account: String
    private let defaults: UserDefaults
    private let installationKey: String

    public init(
        service: String = "com.edmneg.azmn.session",
        account: String = "session",
        defaults: UserDefaults = .standard,
        installationKey: String = "azmn.installationId"
    ) {
        self.service = service
        self.account = account
        self.defaults = defaults
        self.installationKey = installationKey
    }

    public func read() -> AzmnSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // A blob this build cannot read (key changed, older format) is not a session: drop it and ask for a sign-in.
        guard let session = try? decoder.decode(AzmnSession.self, from: data) else {
            clear()
            return nil
        }
        return session
    }

    public func write(_ session: AzmnSession) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(session)
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        // Replace rather than update: SecItemUpdate on a missing item is an error, and delete-then-add is two calls
        // either way.
        clear()
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw AuthFailure.transient(reason: "keychain write failed (\(status))")
        }
    }

    public func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    public func installationId() -> String {
        if let existing = defaults.string(forKey: installationKey), !existing.isEmpty { return existing }
        // The server requires 16-128 characters of [A-Za-z0-9_-]; a UUID without dashes is 32.
        let created = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        defaults.set(created, forKey: installationKey)
        return created
    }
}
