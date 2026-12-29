//
//  SecretStore.swift
//  KeyTick
//
//  Protocol abstraction for secret storage (macOS Keychain in production,
//  in-memory store in unit tests).
//  AlpWare Studio — © 2026
//

import Foundation

public protocol SecretStore: Sendable {
    func loadAllSecrets() throws -> [UUID: String]
    func replaceAllSecrets(_ secrets: [UUID: String]) throws
    func deleteAllSecrets() throws
}

public final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [UUID: String]

    public init(initial: [UUID: String] = [:]) {
        self.storage = initial
    }

    public func loadAllSecrets() throws -> [UUID: String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    public func replaceAllSecrets(_ secrets: [UUID: String]) throws {
        lock.lock()
        defer { lock.unlock() }
        storage = secrets
    }

    public func deleteAllSecrets() throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeAll()
    }
}
