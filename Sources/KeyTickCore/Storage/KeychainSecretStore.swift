//
//  KeychainSecretStore.swift
//  KeyTick
//
//  Stores all TOTP secret keys securely inside macOS Keychain as a single
//  generic-password vault entry. Keeping secrets in one entry avoids repeated
//  Keychain authorization prompts while preserving atomic updates and zero
//  plaintext secret storage on disk.
//  AlpWare Studio — © 2026
//

import Foundation
import Security

public enum KeychainError: LocalizedError, Sendable {
    case encodingFailed
    case decodingFailed
    case unexpectedStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return String(localized: "The secret keys could not be encoded.")
        case .decodingFailed:
            return String(localized: "The secret keys in Keychain could not be read.")
        case .unexpectedStatus(let status):
            if let message = SecCopyErrorMessageString(status, nil) as String? {
                return String(localized: "Keychain error (\(String(status))): \(message)")
            }
            return String(localized: "Keychain error (\(String(status))).")
        }
    }
}

public struct KeychainSecretStore: SecretStore {
    public let service: String
    public let account: String

    public init(
        service: String = AppBranding.keychainService,
        account: String = AppBranding.keychainAccount
    ) {
        self.service = service
        self.account = account
    }

    /// Sits beside the account IDs; versions before 1.2.0 skip it.
    private static let lockKey = "lock"

    public func load() throws -> Vault {
        var query = baseQuery()
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            return Vault()
        }
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
        guard let data = result as? Data else {
            throw KeychainError.decodingFailed
        }

        guard let rawMap = try? JSONDecoder().decode([String: String].self, from: data) else {
            throw KeychainError.decodingFailed
        }

        var vault = Vault(isLockEnabled: rawMap[Self.lockKey] != nil)
        for (key, value) in rawMap {
            if let id = UUID(uuidString: key) { vault.secrets[id] = value }
        }
        return vault
    }

    public func save(_ vault: Vault) throws {
        if vault == Vault() {
            try delete()
            return
        }

        var stringMap = Dictionary(uniqueKeysWithValues: vault.secrets.map { ($0.key.uuidString, $0.value) })
        if vault.isLockEnabled { stringMap[Self.lockKey] = "on" }
        guard let data = try? JSONEncoder().encode(stringMap) else {
            throw KeychainError.encodingFailed
        }

        let searchQuery = baseQuery()
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]

        let updateStatus = SecItemUpdate(searchQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus != errSecItemNotFound {
            throw KeychainError.unexpectedStatus(updateStatus)
        }

        var addQuery = baseQuery()
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrLabel as String] = "KeyTick 2FA Vault (AlpWare Studio)"
        addQuery[kSecAttrDescription as String] = "KeyTick TOTP secret keys"
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        addQuery[kSecAttrSynchronizable as String] = kCFBooleanFalse

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainError.unexpectedStatus(addStatus)
        }
    }

    public func delete() throws {
        let status = SecItemDelete(baseQuery() as CFDictionary)
        if status == errSecSuccess || status == errSecItemNotFound {
            return
        }
        throw KeychainError.unexpectedStatus(status)
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
