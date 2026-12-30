//
//  Models.swift
//  KeyTick
//
//  AlpWare Studio — © 2026
//

import Foundation

public enum AppBranding {
    public static let appName = "KeyTick"
    public static let studioName = "AlpWare Studio"
    public static let bundleIdentifier = "com.alpwarestudio.KeyTick"
    /// From Info.plist, the single place where the version is written.
    public static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    public static let copyright = "© 2026 AlpWare Studio"
    public static let keychainService = "com.alpwarestudio.KeyTick.vault"
    public static let keychainAccount = "totp-secrets-v1"
}

public enum OTPAlgorithm: String, Codable, CaseIterable, Identifiable, Sendable {
    case sha1 = "SHA1"
    case sha256 = "SHA256"
    case sha512 = "SHA512"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sha1: return "SHA-1"
        case .sha256: return "SHA-256"
        case .sha512: return "SHA-512"
        }
    }

    public init?(parsing raw: String?) {
        guard let normalized = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .replacingOccurrences(of: "-", with: ""),
              !normalized.isEmpty else {
            return nil
        }
        switch normalized {
        case "SHA1": self = .sha1
        case "SHA256": self = .sha256
        case "SHA512": self = .sha512
        default: return nil
        }
    }
}

/// User-defined section used to organize accounts ("Work", "Personal"…).
public struct OTPGroup: Identifiable, Codable, Equatable, Hashable, Sendable {
    public static let colorCount = 8

    public let id: UUID
    public var name: String
    /// Index into the shared accent palette (0..<colorCount).
    public var colorIndex: Int
    public var sortOrder: Int
    public var isCollapsed: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        colorIndex: Int = 0,
        sortOrder: Int = 0,
        isCollapsed: Bool = false
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.colorIndex = max(0, colorIndex) % Self.colorCount
        self.sortOrder = sortOrder
        self.isCollapsed = isCollapsed
    }
}

/// One visual section of the account list, in display order.
public struct AccountSection: Identifiable, Equatable, Sendable {
    public enum Kind: Hashable, Sendable {
        case pinned
        case group(UUID)
        case ungrouped
    }

    public let kind: Kind
    public let title: String
    public let group: OTPGroup?
    public let accounts: [OTPAccount]

    public var id: Kind { kind }
}

/// Non-secret metadata stored in Application Support.
/// The Base32/raw secret bytes are stored strictly in macOS Keychain.
public struct OTPAccount: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public var issuer: String
    public var accountName: String
    public var algorithm: OTPAlgorithm
    public var digits: Int
    public var period: Int
    public var isPinned: Bool
    public var sortOrder: Int
    public var createdAt: Date
    /// Optional user-chosen title. Never replaces `issuer`, so exports stay compatible.
    public var customTitle: String?
    public var groupID: UUID?

    public init(
        id: UUID = UUID(),
        issuer: String,
        accountName: String = "",
        algorithm: OTPAlgorithm = .sha1,
        digits: Int = 6,
        period: Int = 30,
        isPinned: Bool = false,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        customTitle: String? = nil,
        groupID: UUID? = nil
    ) {
        self.id = id
        self.issuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        self.accountName = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.algorithm = algorithm
        self.digits = max(6, min(8, digits))
        self.period = max(10, min(120, period))
        self.isPinned = isPinned
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.customTitle = Self.normalizedTitle(customTitle)
        self.groupID = groupID
    }

    public static func normalizedTitle(_ raw: String?) -> String? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    public var displayTitle: String {
        if let customTitle = Self.normalizedTitle(customTitle) {
            return customTitle
        }
        return serviceTitle
    }

    /// Issuer-based title, ignoring any custom title.
    public var serviceTitle: String {
        if !issuer.isEmpty {
            return issuer
        }
        if !accountName.isEmpty {
            return accountName
        }
        return String(localized: "Unknown service")
    }

    public var displaySubtitle: String? {
        if let customTitle = Self.normalizedTitle(customTitle) {
            var parts: [String] = []
            for part in [issuer, accountName] where !part.isEmpty
                && part.caseInsensitiveCompare(customTitle) != .orderedSame
                && !parts.contains(where: { $0.caseInsensitiveCompare(part) == .orderedSame }) {
                parts.append(part)
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
        guard !issuer.isEmpty, !accountName.isEmpty else { return nil }
        if issuer.caseInsensitiveCompare(accountName) == .orderedSame {
            return nil
        }
        return accountName
    }

    public var monogram: String {
        let source = displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = source.first {
            return String(first).uppercased()
        }
        return "?"
    }

    /// Deterministic color hue bucket (0..<8) derived from the issuer name.
    public var accentBucket: Int {
        let normalized = serviceTitle.lowercased()
        var hash: UInt64 = 5381
        for byte in normalized.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return Int(hash % 8)
    }

    public func matches(query: String, groupName: String? = nil) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let tokens = trimmed
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .split(whereSeparator: { $0.isWhitespace })
        let haystack = "\(customTitle ?? "") \(issuer) \(accountName) \(groupName ?? "")"
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        return tokens.allSatisfy { haystack.contains($0) }
    }
}

/// A parsed account ready to be reviewed in the bulk import preview screen.
public struct ImportedOTPEntry: Identifiable, Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        case ready
        case duplicate
        case skipped(reason: String)
        case invalid(reason: String)

        public var isImportable: Bool {
            switch self {
            case .ready, .duplicate: return true
            case .skipped, .invalid: return false
            }
        }
    }

    public let id: UUID
    public var issuer: String
    public var accountName: String
    public var secretBase32: String
    public var algorithm: OTPAlgorithm
    public var digits: Int
    public var period: Int
    public var sourceLabel: String
    public var status: Status
    public var isSelected: Bool
    // Organization details, only present when restoring a KeyTick backup.
    public var customTitle: String?
    public var groupName: String?
    public var groupColorIndex: Int?
    public var isPinned: Bool

    public init(
        id: UUID = UUID(),
        issuer: String,
        accountName: String,
        secretBase32: String,
        algorithm: OTPAlgorithm = .sha1,
        digits: Int = 6,
        period: Int = 30,
        sourceLabel: String = "",
        status: Status = .ready,
        isSelected: Bool = true,
        customTitle: String? = nil,
        groupName: String? = nil,
        groupColorIndex: Int? = nil,
        isPinned: Bool = false
    ) {
        self.id = id
        self.issuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        self.accountName = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.secretBase32 = secretBase32
        self.algorithm = algorithm
        self.digits = digits
        self.period = period
        self.sourceLabel = sourceLabel
        self.status = status
        self.isSelected = isSelected
        self.customTitle = OTPAccount.normalizedTitle(customTitle)
        self.groupName = OTPAccount.normalizedTitle(groupName)
        self.groupColorIndex = groupColorIndex
        self.isPinned = isPinned
    }

    /// An entry that is only listed to say why it cannot be imported.
    static func rejected(
        _ status: Status, issuer: String, accountName: String = "", sourceLabel: String
    ) -> ImportedOTPEntry {
        ImportedOTPEntry(
            issuer: issuer.isEmpty ? accountName : issuer,
            accountName: issuer.isEmpty ? "" : accountName,
            secretBase32: "",
            sourceLabel: sourceLabel,
            status: status,
            isSelected: false
        )
    }

    public var signature: DuplicateSignature {
        DuplicateSignature(secretBase32: secretBase32, issuer: issuer, accountName: accountName)
    }

    public var displayTitle: String {
        if let customTitle { return customTitle }
        if !issuer.isEmpty { return issuer }
        if !accountName.isEmpty { return accountName }
        return String(localized: "Unknown service")
    }

    public func toAccount(sortOrder: Int = 0, groupID: UUID? = nil) -> OTPAccount {
        OTPAccount(
            issuer: issuer.isEmpty ? accountName : issuer,
            accountName: issuer.isEmpty ? "" : accountName,
            algorithm: algorithm,
            digits: digits,
            period: period,
            isPinned: isPinned,
            sortOrder: sortOrder,
            customTitle: customTitle,
            groupID: groupID
        )
    }
}

public struct ImportBatchResult: Equatable, Sendable {
    public var entries: [ImportedOTPEntry]
    public var warnings: [String]

    public init(entries: [ImportedOTPEntry] = [], warnings: [String] = []) {
        self.entries = entries
        self.warnings = warnings
    }

    public var readyCount: Int {
        entries.filter { $0.status == .ready }.count
    }

    public var duplicateCount: Int {
        entries.filter { $0.status == .duplicate }.count
    }

    public var skippedCount: Int {
        entries.filter {
            if case .skipped = $0.status { return true }
            return false
        }.count
    }

    public var invalidCount: Int {
        entries.filter {
            if case .invalid = $0.status { return true }
            return false
        }.count
    }
}

public struct DuplicateSignature: Hashable, Sendable {
    public let normalizedSecret: String
    public let normalizedIssuer: String
    public let normalizedAccount: String

    public init(secretBase32: String, issuer: String, accountName: String) {
        self.normalizedSecret = Base32.normalize(secretBase32)
        self.normalizedIssuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // Some apps repeat the issuer as the account name when no account is set.
        let account = accountName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.normalizedAccount = account == normalizedIssuer ? "" : account
    }
}
