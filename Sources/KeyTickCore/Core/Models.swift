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
    public static let version = "1.0.0"
    public static let build = "1"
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

    public init(
        id: UUID = UUID(),
        issuer: String,
        accountName: String = "",
        algorithm: OTPAlgorithm = .sha1,
        digits: Int = 6,
        period: Int = 30,
        isPinned: Bool = false,
        sortOrder: Int = 0,
        createdAt: Date = Date()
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
    }

    public var displayTitle: String {
        if !issuer.isEmpty {
            return issuer
        }
        if !accountName.isEmpty {
            return accountName
        }
        return "Bilinmeyen Servis"
    }

    public var displaySubtitle: String? {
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
        let normalized = displayTitle.lowercased()
        var hash: UInt64 = 5381
        for byte in normalized.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return Int(hash % 8)
    }

    public func matches(query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let tokens = trimmed
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .split(whereSeparator: { $0.isWhitespace })
        let haystack = "\(issuer) \(accountName)"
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
        isSelected: Bool = true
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
    }

    public var displayTitle: String {
        if !issuer.isEmpty { return issuer }
        if !accountName.isEmpty { return accountName }
        return "Bilinmeyen Servis"
    }

    public func toAccount(sortOrder: Int = 0) -> OTPAccount {
        OTPAccount(
            issuer: issuer.isEmpty ? accountName : issuer,
            accountName: issuer.isEmpty ? "" : accountName,
            algorithm: algorithm,
            digits: digits,
            period: period,
            isPinned: false,
            sortOrder: sortOrder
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
        self.normalizedAccount = accountName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
