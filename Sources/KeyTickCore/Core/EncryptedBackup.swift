//
//  EncryptedBackup.swift
//  KeyTick
//
//  Password-protected `.keytick` backup: PBKDF2-HMAC-SHA256 key derivation and
//  AES-256-GCM. Unlike otpauth text it also keeps titles, groups, pins and order.
//  AlpWare Studio — © 2026
//

import CommonCrypto
import CryptoKit
import Foundation

public enum EncryptedBackupError: LocalizedError, Equatable, Sendable {
    case unreadableFile
    case unsupportedVersion
    case wrongPassword
    case emptyPassword
    case keyDerivationFailed

    public var errorDescription: String? {
        switch self {
        case .unreadableFile: return String(localized: "The file is not a valid KeyTick backup.")
        case .unsupportedVersion: return String(localized: "This backup was made with a newer version of KeyTick.")
        case .wrongPassword: return String(localized: "Wrong password, or the backup file is damaged.")
        case .emptyPassword: return String(localized: "The password cannot be empty.")
        case .keyDerivationFailed: return String(localized: "The encryption key could not be created.")
        }
    }
}

public enum EncryptedBackup {
    public static let fileExtension = "keytick"
    static let formatName = "keytick-backup"
    static let iterations = 600_000
    /// Upper bound accepted from a file, so a crafted backup cannot hang the app.
    static let maximumIterations = 5_000_000

    private struct Envelope: Codable {
        var format: String
        var version: Int
        var iterations: Int
        var salt: Data
        var sealed: Data
    }

    private struct Record: Codable {
        var uri: String
        var title: String?
        var group: String?
        var groupColor: Int?
        var pinned: Bool
    }

    public static func isBackup(_ data: Data) -> Bool {
        (try? JSONDecoder().decode(Envelope.self, from: data))?.format == formatName
    }

    public static func encrypt(_ items: [ExportItem], password: String) throws -> Data {
        guard !password.isEmpty else { throw EncryptedBackupError.emptyPassword }
        let records = items.map { item in
            Record(
                uri: OTPAuthURI.makeURI(for: item.account, secretBase32: item.secretBase32),
                title: item.account.customTitle,
                group: item.group?.name,
                groupColor: item.group?.colorIndex,
                pinned: item.account.isPinned
            )
        }

        var generator = SystemRandomNumberGenerator()
        let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
        let key = try deriveKey(password: password, salt: salt, iterations: iterations)
        guard let sealed = try AES.GCM.seal(JSONEncoder().encode(records), using: key).combined else {
            throw EncryptedBackupError.keyDerivationFailed
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(
            Envelope(format: formatName, version: 1, iterations: iterations, salt: salt, sealed: sealed)
        )
    }

    public static func decrypt(
        _ data: Data,
        password: String,
        sourceLabel: String = String(localized: "KeyTick Backup"),
        existingSignatures: Set<DuplicateSignature> = []
    ) throws -> ImportBatchResult {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.format == formatName,
              (1...maximumIterations).contains(envelope.iterations) else {
            throw EncryptedBackupError.unreadableFile
        }
        guard envelope.version == 1 else { throw EncryptedBackupError.unsupportedVersion }

        let key = try deriveKey(password: password, salt: envelope.salt, iterations: envelope.iterations)
        guard let box = try? AES.GCM.SealedBox(combined: envelope.sealed),
              let plain = try? AES.GCM.open(box, using: key) else {
            throw EncryptedBackupError.wrongPassword
        }
        guard let records = try? JSONDecoder().decode([Record].self, from: plain) else {
            throw EncryptedBackupError.unreadableFile
        }

        var warnings: [String] = []
        let entries = records.compactMap { record -> ImportedOTPEntry? in
            do {
                var entry = try OTPAuthURI.parse(record.uri, sourceLabel: sourceLabel)
                entry.customTitle = OTPAccount.normalizedTitle(record.title)
                entry.groupName = OTPAccount.normalizedTitle(record.group)
                entry.groupColorIndex = record.groupColor
                entry.isPinned = record.pinned
                return entry
            } catch {
                warnings.append(error.localizedDescription)
                return nil
            }
        }
        return ImportParser.deduplicate(
            ImportBatchResult(entries: entries, warnings: warnings),
            existingSignatures: existingSignatures
        )
    }

    private static func deriveKey(password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        // Normalize so the same password typed on another keyboard layout yields the same bytes.
        let passwordBytes = Array(password.precomposedStringWithCanonicalMapping.utf8CString)
        var derived = [UInt8](repeating: 0, count: 32)
        let status = salt.withUnsafeBytes { saltBuffer in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                passwordBytes, passwordBytes.count - 1,
                saltBuffer.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                UInt32(iterations),
                &derived, derived.count
            )
        }
        guard status == kCCSuccess else { throw EncryptedBackupError.keyDerivationFailed }
        return SymmetricKey(data: derived)
    }
}
