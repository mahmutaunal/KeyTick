//
//  AccountRepository.swift
//  KeyTick
//
//  Persists strictly non-secret account metadata (issuer, account name,
//  algorithm, digits, period, pin/order) in Application Support with 0600 permissions.
//  Secret keys are NEVER written to this file.
//  AlpWare Studio — © 2026
//

import Foundation

public protocol AccountMetadataStore: Sendable {
    func loadAccounts() throws -> [OTPAccount]
    func saveAccounts(_ accounts: [OTPAccount]) throws
    func loadGroups() throws -> [OTPGroup]
    func saveGroups(_ groups: [OTPGroup]) throws
    /// Removes every account AND group record.
    func deleteAllAccounts() throws
}

public final class InMemoryAccountMetadataStore: AccountMetadataStore, @unchecked Sendable {
    private let lock = NSLock()
    private var accounts: [OTPAccount]
    private var groups: [OTPGroup] = []

    public init(initial: [OTPAccount] = []) {
        self.accounts = initial
    }

    public func loadGroups() throws -> [OTPGroup] {
        lock.lock()
        defer { lock.unlock() }
        return groups
    }

    public func saveGroups(_ groups: [OTPGroup]) throws {
        lock.lock()
        defer { lock.unlock() }
        self.groups = groups
    }

    public func loadAccounts() throws -> [OTPAccount] {
        lock.lock()
        defer { lock.unlock() }
        return accounts
    }

    public func saveAccounts(_ accounts: [OTPAccount]) throws {
        lock.lock()
        defer { lock.unlock() }
        self.accounts = accounts
    }

    public func deleteAllAccounts() throws {
        lock.lock()
        defer { lock.unlock() }
        accounts.removeAll()
        groups.removeAll()
    }
}

public struct FileAccountRepository: AccountMetadataStore {
    public let fileURL: URL

    private var groupsFileURL: URL {
        fileURL.deletingLastPathComponent().appendingPathComponent("groups.json")
    }

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
            self.fileURL = appSupport
                .appendingPathComponent(AppBranding.bundleIdentifier, isDirectory: true)
                .appendingPathComponent("accounts.json")
        }
    }

    public func loadAccounts() throws -> [OTPAccount] {
        try load([OTPAccount].self, from: fileURL) ?? []
    }

    public func saveAccounts(_ accounts: [OTPAccount]) throws {
        try save(accounts, to: fileURL)
    }

    public func loadGroups() throws -> [OTPGroup] {
        try load([OTPGroup].self, from: groupsFileURL) ?? []
    }

    public func saveGroups(_ groups: [OTPGroup]) throws {
        try save(groups, to: groupsFileURL)
    }

    private func load<T: Decodable>(_ type: T.Type, from url: URL) throws -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: Data(contentsOf: url))
    }

    private func save<T: Encodable>(_ value: T, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        try data.write(to: url, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public func deleteAllAccounts() throws {
        for url in [fileURL, groupsFileURL] where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
