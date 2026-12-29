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
            return "Gizli anahtar verisi kodlanamadı."
        case .decodingFailed:
            return "Keychain'deki gizli anahtar verisi çözümlenemedi."
        case .unexpectedStatus(let status):
            if let message = SecCopyErrorMessageString(status, nil) as String? {
                return "Keychain hatası (\(status)): \(message)"
            }
            return "Keychain hatası (\(status))."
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

    public func loadAllSecrets() throws -> [UUID: String] {
        var query = baseQuery()
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            return [:]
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

        var decoded: [UUID: String] = [:]
        decoded.reserveCapacity(rawMap.count)
        for (key, value) in rawMap {
            if let uuid = UUID(uuidString: key) {
                decoded[uuid] = value
            }
        }
        return decoded
    }

    public func replaceAllSecrets(_ secrets: [UUID: String]) throws {
        if secrets.isEmpty {
            try deleteAllSecrets()
            return
        }

        let stringMap = Dictionary(uniqueKeysWithValues: secrets.map { ($0.key.uuidString, $0.value) })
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
        addQuery[kSecAttrDescription as String] = "KeyTick TOTP gizli anahtarları"
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        addQuery[kSecAttrSynchronizable as String] = kCFBooleanFalse

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainError.unexpectedStatus(addStatus)
        }
    }

    public func deleteAllSecrets() throws {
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
