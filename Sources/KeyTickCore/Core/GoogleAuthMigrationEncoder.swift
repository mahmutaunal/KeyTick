//
//  GoogleAuthMigrationEncoder.swift
//  KeyTick
//
//  Builds `otpauth-migration://offline?data=...` URIs that Google Authenticator
//  (and compatible apps) can scan to import many accounts at once.
//  AlpWare Studio — © 2026
//

import Foundation

public struct ExportItem: Equatable, Sendable {
    public let account: OTPAccount
    public let secretBase32: String
    public let group: OTPGroup?

    public init(account: OTPAccount, secretBase32: String, group: OTPGroup? = nil) {
        self.account = account
        self.secretBase32 = secretBase32
        self.group = group
    }
}

public enum GoogleAuthMigrationEncoder {
    /// Google Authenticator itself puts at most 10 accounts into one code.
    public static let accountsPerCode = 10

    /// The format has no period field and only knows 6 or 8 digits.
    public static func supports(_ account: OTPAccount) -> Bool {
        account.period == 30 && (account.digits == 6 || account.digits == 8)
    }

    /// Returns one URI per QR code. Unsupported accounts must be filtered out by the caller.
    public static func makeURIs(
        for items: [ExportItem],
        batchID: UInt64 = UInt64.random(in: 1...UInt64(Int32.max))
    ) -> [String] {
        let supported = items.filter { supports($0.account) }
        let chunks = stride(from: 0, to: supported.count, by: accountsPerCode).map {
            Array(supported[$0..<min($0 + accountsPerCode, supported.count)])
        }

        return chunks.enumerated().map { index, chunk in
            var payload = Data()
            for item in chunk {
                appendBytes(otpParameters(for: item), field: 1, to: &payload)
            }
            appendVarint(1, field: 2, to: &payload) // version
            appendVarint(UInt64(chunks.count), field: 3, to: &payload)
            appendVarint(UInt64(index), field: 4, to: &payload)
            appendVarint(batchID, field: 5, to: &payload)

            let encoded = payload.base64EncodedString()
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            return "otpauth-migration://offline?data=\(encoded)"
        }
    }

    private static func otpParameters(for item: ExportItem) -> Data {
        let account = item.account
        var message = Data()
        appendBytes((try? Base32.decode(item.secretBase32)) ?? Data(), field: 1, to: &message)
        let name = account.accountName.isEmpty ? account.serviceTitle : account.accountName
        appendBytes(Data(name.utf8), field: 2, to: &message)
        appendBytes(Data(account.issuer.utf8), field: 3, to: &message)

        let algorithm: UInt64
        switch account.algorithm {
        case .sha1: algorithm = 1
        case .sha256: algorithm = 2
        case .sha512: algorithm = 3
        }
        appendVarint(algorithm, field: 4, to: &message)
        appendVarint(account.digits == 8 ? 2 : 1, field: 5, to: &message)
        appendVarint(2, field: 6, to: &message) // TOTP
        return message
    }

    private static func appendVarint(_ value: UInt64, field: UInt64, to data: inout Data) {
        writeVarint(field << 3, to: &data)
        writeVarint(value, to: &data)
    }

    private static func appendBytes(_ bytes: Data, field: UInt64, to data: inout Data) {
        writeVarint(field << 3 | 2, to: &data)
        writeVarint(UInt64(bytes.count), to: &data)
        data.append(bytes)
    }

    private static func writeVarint(_ value: UInt64, to data: inout Data) {
        var remaining = value
        while remaining >= 0x80 {
            data.append(UInt8(remaining & 0x7F) | 0x80)
            remaining >>= 7
        }
        data.append(UInt8(remaining))
    }
}
