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

public enum VaultError: LocalizedError, Equatable, Sendable {
    case notLoaded
    case emptyGroupName

    public var errorDescription: String? {
        switch self {
        case .notLoaded:
            return "Kasa açılamadığı için değişiklik kaydedilmedi. Keychain erişimine izin verip tekrar deneyin."
        case .emptyGroupName:
            return "Grup adı boş olamaz."
        }
    }
}

public enum AccountSortRule: Sendable {
    case title
    case newestFirst
}

public enum MenuBarIconStyle: String, CaseIterable, Identifiable, Sendable {
    case badge
    case shield
    case key

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .badge: return "2FA rozeti"
        case .shield: return "Kalkan"
        case .key: return "Anahtar"
        }
    }
}

@MainActor
public final class AuthenticatorStore: ObservableObject {
    @Published public private(set) var accounts: [OTPAccount] = []
    @Published public private(set) var groups: [OTPGroup] = []
    /// False until both metadata and Keychain were read successfully. Writing before that
    /// would replace the whole vault with a partial copy, so every write checks it.
    @Published public private(set) var isVaultLoaded: Bool = false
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

    @Published public var menuBarIconStyle: MenuBarIconStyle {
        didSet { userDefaults.set(menuBarIconStyle.rawValue, forKey: Keys.menuBarIconStyle) }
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
        static let menuBarIconStyle = "keytick.menuBarIconStyle"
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
        self.menuBarIconStyle = userDefaults.string(forKey: Keys.menuBarIconStyle)
            .flatMap(MenuBarIconStyle.init(rawValue:)) ?? .badge

        reload()
    }

    public func reload() {
        do {
            let loadedAccounts = try metadataStore.loadAccounts()
            let loadedGroups = try metadataStore.loadGroups()
            let loadedSecrets = try secretStore.loadAllSecrets()

            self.secretBase32Map = loadedSecrets
            self.decodedSecretCache = [:]
            for (id, base32) in loadedSecrets {
                if let bytes = try? Base32.decode(base32) {
                    self.decodedSecretCache[id] = bytes
                }
            }

            self.groups = loadedGroups.sorted { $0.sortOrder < $1.sortOrder }
            self.accounts = sortAccounts(loadedAccounts)
            self.isVaultLoaded = true
            self.lastErrorMessage = nil
        } catch {
            self.isVaultLoaded = false
            self.lastErrorMessage = error.localizedDescription
        }
    }

    public func filteredAccounts(query: String) -> [OTPAccount] {
        let base = accounts
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return base
        }
        return base.filter { $0.matches(query: query, groupName: group(for: $0)?.name) }
    }

    // MARK: - Sections & Groups

    public func group(for account: OTPAccount) -> OTPGroup? {
        guard let groupID = account.groupID else { return nil }
        return groups.first { $0.id == groupID }
    }

    /// Accounts split into display sections: pinned, each group in order, then the rest.
    /// Concatenating the sections always yields the same order as `accounts`.
    public func sections(query: String = "", includeEmptyGroups: Bool = false) -> [AccountSection] {
        let visible = filteredAccounts(query: query)
        var result: [AccountSection] = []

        let pinned = visible.filter(\.isPinned)
        if !pinned.isEmpty {
            result.append(AccountSection(kind: .pinned, title: "Sabitlenenler", group: nil, accounts: pinned))
        }

        let rest = Dictionary(grouping: visible.filter { !$0.isPinned }) { group(for: $0)?.id }
        for group in groups {
            let members = rest[group.id] ?? []
            if !members.isEmpty || includeEmptyGroups {
                result.append(AccountSection(kind: .group(group.id), title: group.name, group: group, accounts: members))
            }
        }

        if let ungrouped = rest[nil], !ungrouped.isEmpty {
            let title = result.isEmpty ? "Hesaplar" : "Diğer"
            result.append(AccountSection(kind: .ungrouped, title: title, group: nil, accounts: ungrouped))
        }
        return result
    }

    @discardableResult
    public func addGroup(name: String, colorIndex: Int? = nil) throws -> OTPGroup {
        guard let cleanName = OTPAccount.normalizedTitle(name) else { throw VaultError.emptyGroupName }
        if let existing = groups.first(where: { $0.name.localizedCaseInsensitiveCompare(cleanName) == .orderedSame }) {
            return existing
        }
        let group = OTPGroup(
            name: cleanName,
            colorIndex: colorIndex ?? groups.count,
            sortOrder: (groups.map(\.sortOrder).max() ?? -1) + 1
        )
        try saveGroups(groups + [group])
        return group
    }

    public func updateGroup(_ group: OTPGroup) throws {
        guard let cleanName = OTPAccount.normalizedTitle(group.name) else { throw VaultError.emptyGroupName }
        guard let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
        var next = groups
        next[index] = group
        next[index].name = cleanName
        try saveGroups(next)
    }

    public func toggleCollapsed(_ group: OTPGroup) {
        var updated = group
        updated.isCollapsed.toggle()
        capture { try updateGroup(updated) }
    }

    /// Deletes only the group; its accounts are kept and become ungrouped.
    public func deleteGroup(_ group: OTPGroup) {
        capture {
            let nextAccounts = accounts.map { account -> OTPAccount in
                var updated = account
                if updated.groupID == group.id { updated.groupID = nil }
                return updated
            }
            try saveMetadata(accounts: nextAccounts)
            try saveGroups(groups.filter { $0.id != group.id })
        }
    }

    public func moveGroup(_ group: OTPGroup, by offset: Int) {
        guard let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
        let target = max(0, min(groups.count - 1, index + offset))
        guard target != index else { return }
        var next = groups
        next.insert(next.remove(at: index), at: target)
        for position in next.indices { next[position].sortOrder = position }
        capture { try saveGroups(next) }
    }

    /// Moves accounts into a section, placing them before `anchor` (or at the end when nil).
    /// Dropping on "pinned" pins them and keeps their group; any other section unpins them.
    public func moveAccounts(_ ids: Set<UUID>, to section: AccountSection.Kind, before anchor: UUID? = nil) {
        var moving = accounts.filter { ids.contains($0.id) }
        guard !moving.isEmpty else { return }

        // When the anchor itself is moving, use the next account that stays in place.
        var resolvedAnchor = anchor
        if let anchor, ids.contains(anchor), let start = accounts.firstIndex(where: { $0.id == anchor }) {
            resolvedAnchor = accounts[start...].first {
                !ids.contains($0.id) && self.section(of: $0) == section
            }?.id
        }

        for index in moving.indices {
            switch section {
            case .pinned:
                moving[index].isPinned = true
            case .group(let groupID):
                moving[index].isPinned = false
                moving[index].groupID = groupID
            case .ungrouped:
                moving[index].isPinned = false
                moving[index].groupID = nil
            }
        }

        var next = accounts.filter { !ids.contains($0.id) }
        let insertion = resolvedAnchor.flatMap { id in next.firstIndex { $0.id == id } } ?? next.count
        next.insert(contentsOf: moving, at: insertion)
        capture { try saveMetadata(accounts: renumbered(next)) }
    }

    /// Assigns a group without touching pin state (used by menus and bulk actions).
    public func assignGroup(_ groupID: UUID?, to ids: Set<UUID>) {
        update(ids) { $0.groupID = groupID }
    }

    public func setPinned(_ pinned: Bool, for ids: Set<UUID>) {
        update(ids) { $0.isPinned = pinned }
    }

    public func section(of account: OTPAccount) -> AccountSection.Kind {
        if account.isPinned { return .pinned }
        if let group = group(for: account) { return .group(group.id) }
        return .ungrouped
    }

    public func canMove(_ account: OTPAccount, by offset: Int) -> Bool {
        neighbor(of: account, offset: offset) != nil
    }

    /// Moves one step up (-1) or down (+1) inside the account's own section.
    public func moveAccount(_ account: OTPAccount, by offset: Int) {
        guard let neighborID = neighbor(of: account, offset: offset),
              let from = accounts.firstIndex(where: { $0.id == account.id }),
              let to = accounts.firstIndex(where: { $0.id == neighborID }) else { return }
        var next = accounts
        next.swapAt(from, to)
        capture { try saveMetadata(accounts: renumbered(next)) }
    }

    private func neighbor(of account: OTPAccount, offset: Int) -> UUID? {
        let kind = section(of: account)
        let siblings = accounts.filter { section(of: $0) == kind }
        guard let index = siblings.firstIndex(where: { $0.id == account.id }),
              siblings.indices.contains(index + offset) else { return nil }
        return siblings[index + offset].id
    }

    public func sortAllAccounts(by rule: AccountSortRule) {
        let sorted = accounts.sorted { lhs, rhs in
            switch rule {
            case .title:
                let order = lhs.displayTitle.localizedStandardCompare(rhs.displayTitle)
                if order != .orderedSame { return order == .orderedAscending }
                return lhs.accountName.localizedStandardCompare(rhs.accountName) == .orderedAscending
            case .newestFirst:
                return lhs.createdAt > rhs.createdAt
            }
        }
        capture { try saveMetadata(accounts: renumbered(sorted)) }
    }

    /// Restores a previous manual order (undo for sorting).
    public func restoreOrder(_ orderedIDs: [UUID]) {
        let rank = Dictionary(uniqueKeysWithValues: orderedIDs.enumerated().map { ($1, $0) })
        let next = accounts.sorted { (rank[$0.id] ?? .max) < (rank[$1.id] ?? .max) }
        capture { try saveMetadata(accounts: renumbered(next)) }
    }

    private func update(_ ids: Set<UUID>, _ change: (inout OTPAccount) -> Void) {
        var next = accounts
        for index in next.indices where ids.contains(next[index].id) {
            change(&next[index])
        }
        capture { try saveMetadata(accounts: next) }
    }

    private func renumbered(_ input: [OTPAccount]) -> [OTPAccount] {
        var next = input
        for index in next.indices { next[index].sortOrder = index }
        return next
    }

    private func capture(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func saveMetadata(accounts next: [OTPAccount]) throws {
        guard isVaultLoaded else { throw VaultError.notLoaded }
        let sorted = sortAccounts(next)
        try metadataStore.saveAccounts(sorted)
        accounts = sorted
    }

    private func saveGroups(_ next: [OTPGroup]) throws {
        guard isVaultLoaded else { throw VaultError.notLoaded }
        try metadataStore.saveGroups(next)
        groups = next
        accounts = sortAccounts(accounts)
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
        period: Int = 30,
        customTitle: String? = nil,
        groupID: UUID? = nil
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
            sortOrder: nextOrder,
            customTitle: customTitle,
            groupID: groupID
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
            try saveMetadata(accounts: nextAccounts)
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
        deleteAccounts([account.id])
    }

    public func deleteAccounts(_ ids: Set<UUID>) {
        capture {
            try persist(
                accounts: accounts.filter { !ids.contains($0.id) },
                secrets: secretBase32Map.filter { !ids.contains($0.key) }
            )
            for id in ids { decodedSecretCache.removeValue(forKey: id) }
        }
    }

    public func deleteAllAccounts() {
        do {
            try secretStore.deleteAllSecrets()
            try metadataStore.deleteAllAccounts()
            self.accounts = []
            self.groups = []
            self.isVaultLoaded = true
            self.secretBase32Map = [:]
            self.decodedSecretCache = [:]
            self.lastErrorMessage = nil
        } catch {
            self.lastErrorMessage = error.localizedDescription
        }
    }

    /// Commits a bulk import in ONE atomic Keychain write and ONE metadata write.
    @discardableResult
    public func importEntries(_ entries: [ImportedOTPEntry], intoGroup fallbackGroupID: UUID? = nil) throws -> Int {
        let selected = entries.filter { $0.isSelected && $0.status.isImportable }
        guard !selected.isEmpty else { return 0 }
        guard isVaultLoaded else { throw VaultError.notLoaded }

        var nextOrder = (accounts.map(\.sortOrder).max() ?? -1) + 1
        var nextAccounts = accounts
        var nextSecrets = secretBase32Map
        var newDecodedPairs: [(UUID, Data)] = []

        for entry in selected {
            let normalized = Base32.normalize(entry.secretBase32)
            guard let secretBytes = try? Base32.decode(normalized) else { continue }

            // An explicitly chosen target group wins over the one stored in a backup.
            var groupID = fallbackGroupID
            if groupID == nil, let groupName = entry.groupName {
                groupID = try addGroup(name: groupName, colorIndex: entry.groupColorIndex).id
            }
            let account = entry.toAccount(sortOrder: nextOrder, groupID: groupID)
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
    public func exportAsOTPAuthText(ids: Set<UUID>? = nil) -> String {
        let header = "# KeyTick 2FA Dışa Aktarma — AlpWare Studio\n# UYARI: Bu dosya gizli anahtarlar içerir. Güvenli bir yerde saklayın ve paylaşmayın.\n\n"
        let lines = exportItems(ids: ids).map { OTPAuthURI.makeURI(for: $0.account, secretBase32: $0.secretBase32) }
        return header + lines.joined(separator: "\n") + "\n"
    }

    /// Accounts with their secrets, in display order. `nil` means everything.
    public func exportItems(ids: Set<UUID>? = nil) -> [ExportItem] {
        accounts.compactMap { account in
            guard ids?.contains(account.id) ?? true, let secret = secretBase32Map[account.id] else { return nil }
            return ExportItem(account: account, secretBase32: secret, group: group(for: account))
        }
    }

    private func persist(accounts nextAccounts: [OTPAccount], secrets nextSecrets: [UUID: String]) throws {
        guard isVaultLoaded else { throw VaultError.notLoaded }
        // Save secrets to Keychain FIRST so metadata never references missing secrets.
        try secretStore.replaceAllSecrets(nextSecrets)
        let sorted = sortAccounts(nextAccounts)
        try metadataStore.saveAccounts(sorted)

        self.secretBase32Map = nextSecrets
        self.accounts = sorted
        self.lastErrorMessage = nil
    }

    private func sortAccounts(_ input: [OTPAccount]) -> [OTPAccount] {
        let groupRank = Dictionary(uniqueKeysWithValues: groups.enumerated().map { ($1.id, $0) })
        func rank(_ account: OTPAccount) -> Int {
            if account.isPinned { return -1 }
            return account.groupID.flatMap { groupRank[$0] } ?? groups.count
        }
        return input.sorted { lhs, rhs in
            if rank(lhs) != rank(rhs) {
                return rank(lhs) < rank(rhs)
            }
            if lhs.sortOrder != rhs.sortOrder {
                return lhs.sortOrder < rhs.sortOrder
            }
            return lhs.displayTitle.localizedCaseInsensitiveCompare(rhs.displayTitle) == .orderedAscending
        }
    }
}
