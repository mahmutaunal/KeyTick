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
    func deleteAllAccounts() throws
}

public final class InMemoryAccountMetadataStore: AccountMetadataStore, @unchecked Sendable {
    private let lock = NSLock()
    private var accounts: [OTPAccount]

    public init(initial: [OTPAccount] = []) {
        self.accounts = initial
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
    }
}

public struct FileAccountRepository: AccountMetadataStore {
    public let fileURL: URL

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
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([OTPAccount].self, from: data)
    }

    public func saveAccounts(_ accounts: [OTPAccount]) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(accounts)
        try data.write(to: fileURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    public func deleteAllAccounts() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }
}
