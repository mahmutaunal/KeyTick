//
//  GoogleAuthMigrationDecoder.swift
//  KeyTick
//
//  Zero-dependency Protobuf wire-format decoder for Google Authenticator
//  `otpauth-migration://offline?data=...` batch exports.
//  AlpWare Studio — © 2026
//

import Foundation

public enum GoogleAuthMigrationError: LocalizedError, Equatable, Sendable {
    case invalidURI
    case missingPayload
    case invalidBase64
    case malformedProtobuf

    public var errorDescription: String? {
        switch self {
        case .invalidURI:
            return String(localized: "Invalid Google Authenticator export link.")
        case .missingPayload:
            return String(localized: "The export link has no data parameter.")
        case .invalidBase64:
            return String(localized: "The export data is not valid Base64.")
        case .malformedProtobuf:
            return String(localized: "The Google Authenticator export data is damaged or unreadable.")
        }
    }
}

/// One QR code of a Google Authenticator export. Large exports are split over several codes.
public struct GoogleMigrationBatch: Equatable, Sendable {
    public var entries: [ImportedOTPEntry]
    public var batchSize: Int
    public var batchIndex: Int
    public var batchID: UInt64
}

public enum GoogleAuthMigrationDecoder {
    public static func isMigrationURI(_ raw: String) -> Bool {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .hasPrefix("otpauth-migration://")
    }

    public static func decode(uri rawURI: String, sourceLabel: String = "Google Auth") throws -> [ImportedOTPEntry] {
        try decodeBatch(uri: rawURI, sourceLabel: sourceLabel).entries
    }

    public static func decodeBatch(uri rawURI: String, sourceLabel: String = "Google Auth") throws -> GoogleMigrationBatch {
        let trimmed = rawURI.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isMigrationURI(trimmed) else {
            throw GoogleAuthMigrationError.invalidURI
        }

        // Preserve literal '+' if present in raw query value before URLComponents parsing.
        guard let components = URLComponents(string: trimmed),
              let rawDataParam = components.queryItems?.first(where: { $0.name.lowercased() == "data" })?.value,
              !rawDataParam.isEmpty else {
            throw GoogleAuthMigrationError.missingPayload
        }

        let payloadData = try decodeBase64Flexible(rawDataParam)
        return try decodePayload(payloadData, sourceLabel: sourceLabel)
    }

    static func decodePayload(_ data: Data, sourceLabel: String) throws -> GoogleMigrationBatch {
        var reader = ProtobufReader(data: data)
        var entries: [ImportedOTPEntry] = []
        var batchSize = 1
        var batchIndex = 0
        var batchID: UInt64 = 0

        while !reader.isAtEnd {
            let tag = try reader.readVarint()
            let fieldNumber = Int(tag >> 3)
            let wireType = Int(tag & 0x07)

            if fieldNumber == 1 && wireType == 2 {
                let messageBytes = try reader.readLengthDelimited()
                let entry = try parseOtpParameters(messageBytes, sourceLabel: sourceLabel)
                entries.append(entry)
            } else if fieldNumber == 3 && wireType == 0 {
                batchSize = Int(clamping: try reader.readVarint())
            } else if fieldNumber == 4 && wireType == 0 {
                batchIndex = Int(clamping: try reader.readVarint())
            } else if fieldNumber == 5 && wireType == 0 {
                batchID = try reader.readVarint()
            } else {
                try reader.skipField(wireType: wireType)
            }
        }

        return GoogleMigrationBatch(
            entries: entries,
            batchSize: max(1, batchSize),
            batchIndex: batchIndex,
            batchID: batchID
        )
    }

    private static func parseOtpParameters(_ data: Data, sourceLabel: String) throws -> ImportedOTPEntry {
        var reader = ProtobufReader(data: data)
        var secretBytes = Data()
        var name = ""
        var issuer = ""
        var rawAlgorithm: UInt64 = 0
        var rawDigits: UInt64 = 0
        var rawType: UInt64 = 0

        while !reader.isAtEnd {
            let tag = try reader.readVarint()
            let fieldNumber = Int(tag >> 3)
            let wireType = Int(tag & 0x07)

            switch (fieldNumber, wireType) {
            case (1, 2):
                secretBytes = try reader.readLengthDelimited()
            case (2, 2):
                let bytes = try reader.readLengthDelimited()
                name = String(data: bytes, encoding: .utf8) ?? ""
            case (3, 2):
                let bytes = try reader.readLengthDelimited()
                issuer = String(data: bytes, encoding: .utf8) ?? ""
            case (4, 0):
                rawAlgorithm = try reader.readVarint()
            case (5, 0):
                rawDigits = try reader.readVarint()
            case (6, 0):
                rawType = try reader.readVarint()
            default:
                try reader.skipField(wireType: wireType)
            }
        }

        // Split "Issuer:account" if name carries an issuer prefix.
        var parsedIssuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        var parsedAccount = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let colonIndex = parsedAccount.firstIndex(of: ":") {
            let prefix = String(parsedAccount[..<colonIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            let suffix = String(parsedAccount[parsedAccount.index(after: colonIndex)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if parsedIssuer.isEmpty {
                parsedIssuer = prefix
            }
            parsedAccount = suffix
        }

        func rejected(_ status: ImportedOTPEntry.Status) -> ImportedOTPEntry {
            .rejected(status, issuer: parsedIssuer, accountName: parsedAccount, sourceLabel: sourceLabel)
        }

        // Field 6: OtpType (0 = unspecified, 1 = HOTP, 2 = TOTP)
        guard rawType != 1 else {
            return rejected(.skipped(reason: String(localized: "HOTP (counter-based) is not supported")))
        }

        // Field 4: Algorithm (0 = unspecified, 1 = SHA1, 2 = SHA256, 3 = SHA512, 4 = MD5)
        let algorithms: [UInt64: OTPAlgorithm] = [0: .sha1, 1: .sha1, 2: .sha256, 3: .sha512]
        guard let algorithm = algorithms[rawAlgorithm] else {
            let error = OTPAuthURIError.unsupportedAlgorithm(rawAlgorithm == 4 ? "MD5" : String(rawAlgorithm))
            return rejected(.skipped(reason: error.localizedDescription))
        }

        // Field 5: DigitCount (0 = unspecified, 1 = six, 2 = eight)
        let digitCounts: [UInt64: Int] = [0: 6, 1: 6, 2: 8]
        guard let digits = digitCounts[rawDigits] else {
            return rejected(.invalid(reason: OTPAuthURIError.invalidDigits(String(rawDigits)).localizedDescription))
        }

        guard !secretBytes.isEmpty else {
            return rejected(.invalid(reason: String(localized: "Empty secret key")))
        }

        return ImportedOTPEntry(
            issuer: parsedIssuer.isEmpty ? parsedAccount : parsedIssuer,
            accountName: parsedIssuer.isEmpty ? "" : parsedAccount,
            secretBase32: Base32.encode(secretBytes),
            algorithm: algorithm,
            digits: digits,
            sourceLabel: sourceLabel
        )
    }

    private static func decodeBase64Flexible(_ raw: String) throws -> Data {
        var normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "+")
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")

        let remainder = normalized.count % 4
        if remainder != 0 {
            normalized.append(String(repeating: "=", count: 4 - remainder))
        }

        guard let data = Data(base64Encoded: normalized, options: [.ignoreUnknownCharacters]),
              !data.isEmpty else {
            throw GoogleAuthMigrationError.invalidBase64
        }
        return data
    }
}

/// Minimal safe Protobuf binary reader (wire types 0, 1, 2, 5).
private struct ProtobufReader {
    let bytes: [UInt8]
    var offset: Int = 0

    init(data: Data) {
        self.bytes = Array(data)
    }

    var isAtEnd: Bool {
        offset >= bytes.count
    }

    mutating func readVarint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0

        while true {
            guard offset < bytes.count, shift <= 63 else {
                throw GoogleAuthMigrationError.malformedProtobuf
            }
            let byte = bytes[offset]
            offset += 1
            result |= UInt64(byte & 0x7F) << shift
            if (byte & 0x80) == 0 {
                return result
            }
            shift += 7
        }
    }

    mutating func readLengthDelimited() throws -> Data {
        let rawLength = try readVarint()
        guard rawLength <= UInt64(bytes.count - offset) else {
            throw GoogleAuthMigrationError.malformedProtobuf
        }
        let length = Int(rawLength)
        let slice = bytes[offset..<(offset + length)]
        offset += length
        return Data(slice)
    }

    mutating func skipField(wireType: Int) throws {
        switch wireType {
        case 0:
            _ = try readVarint()
        case 1:
            guard offset + 8 <= bytes.count else { throw GoogleAuthMigrationError.malformedProtobuf }
            offset += 8
        case 2:
            _ = try readLengthDelimited()
        case 5:
            guard offset + 4 <= bytes.count else { throw GoogleAuthMigrationError.malformedProtobuf }
            offset += 4
        default:
            throw GoogleAuthMigrationError.malformedProtobuf
        }
    }
}
