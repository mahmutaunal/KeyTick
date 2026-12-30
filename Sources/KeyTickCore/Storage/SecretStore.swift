//
//  SecretStore.swift
//  KeyTick
//
//  Where the vault lives: macOS Keychain in the app, memory in tests and demo mode.
//  AlpWare Studio — © 2026
//

import Foundation

public struct Vault: Equatable, Sendable {
    /// Base32 secrets by account.
    public var secrets: [UUID: String]
    /// Kept next to the secrets on purpose: in a preferences file, anyone at the Mac could
    /// switch the lock off. Here, removing the flag means losing what it protects.
    public var isLockEnabled: Bool

    public init(secrets: [UUID: String] = [:], isLockEnabled: Bool = false) {
        self.secrets = secrets
        self.isLockEnabled = isLockEnabled
    }
}

public protocol SecretStore: Sendable {
    func load() throws -> Vault
    func save(_ vault: Vault) throws
    func delete() throws
}

public final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var vault = Vault()

    public init() {}

    public func load() throws -> Vault { lock.withLock { vault } }
    public func save(_ vault: Vault) throws { lock.withLock { self.vault = vault } }
    public func delete() throws { lock.withLock { vault = Vault() } }
}
