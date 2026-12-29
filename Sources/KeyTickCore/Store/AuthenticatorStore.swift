//
//  AuthenticatorStore.swift
//  KeyTick
//
//  Main observable state coordinator for KeyTick.
//  Caches decoded secret bytes in memory after a single Keychain read so the
//  1-second countdown never hits Keychain on each tick.
//  AlpWare Studio — © 2026
//

import Foundation
import SwiftUI

@MainActor
public final class AuthenticatorStore: ObservableObject {
    @Published public private(set) var accounts: [OTPAccount] = []
    @Published public var lastErrorMessage: String?

    @Published public var autoClearClipboard: Bool {
        didSet { userDefaults.set(autoClearClipboard, forKey: Keys.autoClearClipboard) }
    }
    @Published public var markClipboardConcealed: Bool {
        didSet { userDefaults.set(markClipboardConcealed, forKey: Keys.markClipboardConcealed) }
    }
    @Published public var showAccountSubtitle: Bool {
        didSet { userDefaults.set(showAccountSubtitle, forKey: Keys.showAccountSubtitle) }
    }
    @Published public var showSecondsInRing: Bool {
        didSet { userDefaults.set(showSecondsInRing, forKey: Keys.showSecondsInRing) }
    }

    private let secretStore: any SecretStore
    private let metadataStore: any AccountMetadataStore
    private let userDefaults: UserDefaults
    public let clipboard: ClipboardService

    /// Cached Base32 strings (kept for export/edit) and decoded raw secret bytes (for fast HMAC).
    private var secretBase32Map: [UUID: String] = [:]
    private var decodedSecretCache: [UUID: Data] = [:]

    private enum Keys {
        static let autoClearClipboard = "keytick.autoClearClipboard"
        static let markClipboardConcealed = "keytick.markClipboardConcealed"
        static let showAccountSubtitle = "keytick.showAccountSubtitle"
        static let showSecondsInRing = "keytick.showSecondsInRing"
    }

    public init(
        secretStore: any SecretStore = KeychainSecretStore(),
        metadataStore: any AccountMetadataStore = FileAccountRepository(),
        userDefaults: UserDefaults = .standard,
        clipboard: ClipboardService = ClipboardService()
    ) {
        self.secretStore = secretStore
        self.metadataStore = metadataStore
        self.userDefaults = userDefaults
        self.clipboard = clipboard

        self.autoClearClipboard = userDefaults.object(forKey: Keys.autoClearClipboard) as? Bool ?? true
        self.markClipboardConcealed = userDefaults.object(forKey: Keys.markClipboardConcealed) as? Bool ?? true
        self.showAccountSubtitle = userDefaults.object(forKey: Keys.showAccountSubtitle) as? Bool ?? true
        self.showSecondsInRing = userDefaults.object(forKey: Keys.showSecondsInRing) as? Bool ?? true

        reload()
    }

    public func reload() {
        do {
            let loadedAccounts = try metadataStore.loadAccounts()
            let loadedSecrets = try secretStore.loadAllSecrets()

            self.secretBase32Map = loadedSecrets
            self.decodedSecretCache = [:]
            for (id, base32) in loadedSecrets {
                if let bytes = try? Base32.decode(base32) {
                    self.decodedSecretCache[id] = bytes
                }
            }

            self.accounts = sortAccounts(loadedAccounts)
            self.lastErrorMessage = nil
        } catch {
            self.lastErrorMessage = error.localizedDescription
        }
    }

    public func filteredAccounts(query: String) -> [OTPAccount] {
        let base = accounts
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return base
        }
        return base.filter { $0.matches(query: query) }
    }

    public func hasSecret(for account: OTPAccount) -> Bool {
        decodedSecretCache[account.id] != nil
    }

    public func secretBase32(for account: OTPAccount) -> String? {
        secretBase32Map[account.id]
    }

    public func code(for account: OTPAccount, at date: Date = Date()) -> String? {
        guard let secretBytes = decodedSecretCache[account.id] else {
            return nil
        }
        return TOTPGenerator.generateCode(
            secret: secretBytes,
            at: date,
            period: account.period,
            digits: account.digits,
            algorithm: account.algorithm
        )
    }

    public func copyCode(for account: OTPAccount, at date: Date = Date()) -> String? {
        guard let rawCode = code(for: account, at: date) else { return nil }
        clipboard.copySensitive(
            rawCode,
            autoClearAfter: autoClearClipboard ? 30 : nil,
            markConcealed: markClipboardConcealed
        )
        return rawCode
    }

    public func copySecret(for account: OTPAccount) {
        guard let secret = secretBase32Map[account.id] else { return }
        clipboard.copySensitive(
            secret,
            autoClearAfter: 30,
            markConcealed: true
        )
    }

    public var duplicateSignatures: Set<DuplicateSignature> {
        var result = Set<DuplicateSignature>()
        for account in accounts {
            if let secret = secretBase32Map[account.id] {
                result.insert(
                    DuplicateSignature(
                        secretBase32: secret,
                        issuer: account.issuer,
                        accountName: account.accountName
                    )
                )
            }
        }
        return result
    }

    @discardableResult
    public func addAccount(
        issuer: String,
        accountName: String,
        secretBase32: String,
        algorithm: OTPAlgorithm = .sha1,
        digits: Int = 6,
        period: Int = 30
    ) throws -> OTPAccount {
        let normalized = Base32.normalize(secretBase32)
        let secretBytes = try Base32.decode(normalized)

        let nextOrder = (accounts.map(\.sortOrder).max() ?? -1) + 1
        let newAccount = OTPAccount(
            issuer: issuer,
            accountName: accountName,
            algorithm: algorithm,
            digits: digits,
            period: period,
            isPinned: false,
            sortOrder: nextOrder
        )

        var nextAccounts = accounts
        nextAccounts.append(newAccount)
        var nextSecrets = secretBase32Map
        nextSecrets[newAccount.id] = normalized

        try persist(accounts: nextAccounts, secrets: nextSecrets)
        decodedSecretCache[newAccount.id] = secretBytes
        return newAccount
    }

    public func updateAccount(
        _ account: OTPAccount,
        newSecretBase32: String? = nil
    ) throws {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }

        var nextAccounts = accounts
        nextAccounts[index] = account
        var nextSecrets = secretBase32Map

        if let newSecretBase32, !newSecretBase32.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let normalized = Base32.normalize(newSecretBase32)
            let secretBytes = try Base32.decode(normalized)
            nextSecrets[account.id] = normalized
            try persist(accounts: nextAccounts, secrets: nextSecrets)
            decodedSecretCache[account.id] = secretBytes
        } else {
            try metadataStore.saveAccounts(sortAccounts(nextAccounts))
            self.accounts = sortAccounts(nextAccounts)
        }
    }

    public func togglePin(_ account: OTPAccount) {
        var updated = account
        updated.isPinned.toggle()
        do {
            try updateAccount(updated)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    public func deleteAccount(_ account: OTPAccount) {
        let nextAccounts = accounts.filter { $0.id != account.id }
        var nextSecrets = secretBase32Map
        nextSecrets.removeValue(forKey: account.id)

        do {
            try persist(accounts: nextAccounts, secrets: nextSecrets)
            decodedSecretCache.removeValue(forKey: account.id)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    public func deleteAllAccounts() {
        do {
            try secretStore.deleteAllSecrets()
            try metadataStore.deleteAllAccounts()
            self.accounts = []
            self.secretBase32Map = [:]
            self.decodedSecretCache = [:]
            self.lastErrorMessage = nil
        } catch {
            self.lastErrorMessage = error.localizedDescription
        }
    }

    /// Commits a bulk import in ONE atomic Keychain write and ONE metadata write.
    @discardableResult
    public func importEntries(_ entries: [ImportedOTPEntry]) throws -> Int {
        let selected = entries.filter { $0.isSelected && $0.status.isImportable }
        guard !selected.isEmpty else { return 0 }

        var nextOrder = (accounts.map(\.sortOrder).max() ?? -1) + 1
        var nextAccounts = accounts
        var nextSecrets = secretBase32Map
        var newDecodedPairs: [(UUID, Data)] = []

        for entry in selected {
            let normalized = Base32.normalize(entry.secretBase32)
            guard let secretBytes = try? Base32.decode(normalized) else { continue }

            let account = entry.toAccount(sortOrder: nextOrder)
            nextOrder += 1
            nextAccounts.append(account)
            nextSecrets[account.id] = normalized
            newDecodedPairs.append((account.id, secretBytes))
        }

        guard !newDecodedPairs.isEmpty else { return 0 }

        try persist(accounts: nextAccounts, secrets: nextSecrets)
        for (id, bytes) in newDecodedPairs {
            decodedSecretCache[id] = bytes
        }
        return newDecodedPairs.count
    }

    /// Exports all accounts as Ente Auth-compatible `otpauth://totp/...` lines.
    public func exportAsOTPAuthText() -> String {
        let header = "# KeyTick 2FA Dışa Aktarma — AlpWare Studio\n# UYARI: Bu dosya gizli anahtarlar içerir. Güvenli bir yerde saklayın ve paylaşmayın.\n\n"
        let lines = accounts.compactMap { account -> String? in
            guard let secret = secretBase32Map[account.id] else { return nil }
            return OTPAuthURI.makeURI(for: account, secretBase32: secret)
        }
        return header + lines.joined(separator: "\n") + "\n"
    }

    private func persist(accounts nextAccounts: [OTPAccount], secrets nextSecrets: [UUID: String]) throws {
        // Save secrets to Keychain FIRST so metadata never references missing secrets.
        try secretStore.replaceAllSecrets(nextSecrets)
        let sorted = sortAccounts(nextAccounts)
        try metadataStore.saveAccounts(sorted)

        self.secretBase32Map = nextSecrets
        self.accounts = sorted
        self.lastErrorMessage = nil
    }

    private func sortAccounts(_ input: [OTPAccount]) -> [OTPAccount] {
        input.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }
            return lhs.displayTitle.localizedCaseInsensitiveCompare(rhs.displayTitle) == .orderedAscending
        }
    }
}
