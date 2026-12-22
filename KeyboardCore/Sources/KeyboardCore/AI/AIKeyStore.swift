import Foundation
import Security

/// The user's provider keys, in the keychain and shared with the keyboard extension through the
/// app group (an app group is a keychain access group on iOS). The extension reads keys only
/// with "Allow Full Access", the same permission it needs for the network anyway.
public final class AIKeyStore: @unchecked Sendable {

    public static let shared = AIKeyStore(service: "de.codext.umlaut.ai", accessGroup: KeyboardSettings.appGroup)

    private let service: String
    private let accessGroup: String?
    private let inMemory: Bool
    private let lock = NSLock()
    private var cache: [AIProvider: String?] = [:]
    /// The shared defaults, where earlier versions put a key in plain text when the keychain
    /// refused the access group (missing entitlement). Such a key is moved to the keychain when
    /// it is next read, or dropped (`droppedPlainKey`) when the keychain still refuses it. Only the simulator, whose unsigned builds have no entitlements, still
    /// stores keys here.
    private let plainDefaults: UserDefaults?

    public init(service: String, accessGroup: String?) {
        self.service = service
        self.accessGroup = accessGroup
        self.inMemory = false
        self.plainDefaults = accessGroup.flatMap { UserDefaults(suiteName: $0) }
    }

    /// Keys live only in this process – for tests and previews.
    public init(inMemory: Bool) {
        service = "memory"
        accessGroup = nil
        self.inMemory = inMemory
        plainDefaults = nil
    }

    public func key(for provider: AIProvider) -> String? {
        lock.lock(); defer { lock.unlock() }
        if let cached = cache[provider] { return cached }
        let value = inMemory ? nil : read(provider)
        cache[provider] = .some(value)
        return value
    }

    public func hasKey(for provider: AIProvider) -> Bool {
        guard let k = key(for: provider) else { return false }
        return !k.isEmpty
    }

    /// Providers with a key, in picker order.
    public var configuredProviders: [AIProvider] { AIProvider.allCases.filter(hasKey) }

    /// Stores or, with nil / an empty string, removes the key. Returns false when the keychain
    /// refused the key; it is not kept anywhere then, and a key stored before stays in place.
    @discardableResult
    public func setKey(_ key: String?, for provider: AIProvider) -> Bool {
        let trimmed = key?.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = (trimmed?.isEmpty ?? true) ? nil : trimmed
        lock.lock(); defer { lock.unlock() }
        let stored = inMemory || write(value, for: provider)
        if stored {
            cache[provider] = .some(value)
        } else {
            cache.removeValue(forKey: provider)     // the next read finds the key stored before
        }
        plainDefaults?.removeObject(forKey: Self.droppedKey)
        return stored
    }

    /// A key an earlier version had stored in plain text was removed because the keychain refuses
    /// it, so the user has to be told. Reset by the next `setKey`.
    public var droppedPlainKey: Bool { plainDefaults?.bool(forKey: Self.droppedKey) ?? false }

    /// Forgets cached values so the next read sees what the other process stored.
    public func invalidateCache() {
        lock.lock(); defer { lock.unlock() }
        cache.removeAll()
    }

    // MARK: Keychain

    static let plainPrefix = "ai.key."
    private static let droppedKey = "ai.plainKeyDropped"

    private func query(_ provider: AIProvider) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.rawValue,
        ]
#if os(iOS)
        if let accessGroup { q[kSecAttrAccessGroup as String] = accessGroup }
#endif
        return q
    }

    private func read(_ provider: AIProvider) -> String? {
        var q = query(provider)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data, let s = String(data: data, encoding: .utf8) {
            // A plain copy next to it is a leftover.
            if plainDefaults?.object(forKey: Self.plainPrefix + provider.rawValue) != nil {
                plainDefaults?.removeObject(forKey: Self.plainPrefix + provider.rawValue)
            }
            return s
        }
        guard let plain = plainDefaults?.string(forKey: Self.plainPrefix + provider.rawValue) else { return nil }
#if targetEnvironment(simulator)
        return plain
#else
        switch store(plain, for: provider) {
        case errSecSuccess:
            plainDefaults?.removeObject(forKey: Self.plainPrefix + provider.rawValue)
            return plain
        case errSecMissingEntitlement where !KeyboardSettings.isExtension:
            // Refused for good. Only the app decides that: the keyboard may merely lack "Full Access".
            plainDefaults?.removeObject(forKey: Self.plainPrefix + provider.rawValue)
            plainDefaults?.set(true, forKey: Self.droppedKey)
            return nil
        default:
            return nil      // e.g. before the first unlock: tried again on the next read
        }
#endif
    }

    /// Replaces (or with nil removes) the key in the shared keychain group. Returns whether the
    /// key is where it should be.
    private func write(_ value: String?, for provider: AIProvider) -> Bool {
        plainDefaults?.removeObject(forKey: Self.plainPrefix + provider.rawValue)
        guard let value else {
            SecItemDelete(query(provider) as CFDictionary)
            return true
        }
        if store(value, for: provider) == errSecSuccess { return true }
#if targetEnvironment(simulator)
        plainDefaults?.set(value, forKey: Self.plainPrefix + provider.rawValue)
        return true
#else
        return false
#endif
    }

    /// Changes the item in place, or adds it when there is none: a refused new key never costs
    /// the old one.
    private func store(_ value: String, for provider: AIProvider) -> OSStatus {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query(provider) as CFDictionary, attributes as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        return SecItemAdd(query(provider).merging(attributes) { $1 } as CFDictionary, nil)
    }
}
