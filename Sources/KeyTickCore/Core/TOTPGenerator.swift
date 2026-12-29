//
//  TOTPGenerator.swift
//  KeyTick
//
//  RFC 6238 / RFC 4226 TOTP generator backed by Apple CryptoKit.
//  AlpWare Studio — © 2026
//

import CryptoKit
import Foundation

public enum TOTPGenerator {
    /// Generates an RFC 6238 TOTP code for the given secret bytes and timestamp.
    public static func generateCode(
        secret: Data,
        at date: Date = Date(),
        period: Int = 30,
        digits: Int = 6,
        algorithm: OTPAlgorithm = .sha1
    ) -> String {
        let safePeriod = max(1, period)
        let safeDigits = max(6, min(8, digits))
        let unixSeconds = max(0, Int64(floor(date.timeIntervalSince1970)))
        let counter = UInt64(unixSeconds / Int64(safePeriod))
        return generateHOTP(secret: secret, counter: counter, digits: safeDigits, algorithm: algorithm)
    }

    /// Generates an RFC 4226 HOTP code for the given 64-bit counter.
    public static func generateHOTP(
        secret: Data,
        counter: UInt64,
        digits: Int = 6,
        algorithm: OTPAlgorithm = .sha1
    ) -> String {
        var bigEndianCounter = counter.bigEndian
        let counterData = Data(bytes: &bigEndianCounter, count: MemoryLayout<UInt64>.size)
        let hashBytes = computeHMAC(key: secret, message: counterData, algorithm: algorithm)

        guard hashBytes.count >= 20 else {
            return String(repeating: "0", count: digits)
        }

        let offset = Int(hashBytes[hashBytes.count - 1] & 0x0F)
        guard offset + 3 < hashBytes.count else {
            return String(repeating: "0", count: digits)
        }

        let truncatedHash: UInt32 =
            (UInt32(hashBytes[offset] & 0x7F) << 24) |
            (UInt32(hashBytes[offset + 1]) << 16) |
            (UInt32(hashBytes[offset + 2]) << 8) |
            UInt32(hashBytes[offset + 3])

        let modulus: UInt32 = pow10(digits)
        let otp = truncatedHash % modulus
        let raw = String(otp)
        if raw.count >= digits {
            return raw
        }
        return String(repeating: "0", count: digits - raw.count) + raw
    }

    /// Remaining whole seconds in the current TOTP window (`1...period`).
    public static func remainingSeconds(at date: Date = Date(), period: Int = 30) -> Int {
        let safePeriod = max(1, period)
        let elapsed = Int(floor(date.timeIntervalSince1970)) % safePeriod
        let normalizedElapsed = elapsed < 0 ? elapsed + safePeriod : elapsed
        return safePeriod - normalizedElapsed
    }

    /// Remaining fractional progress in `(0, 1]` for smooth countdown rings.
    public static func remainingFraction(at date: Date = Date(), period: Int = 30) -> Double {
        let safePeriod = Double(max(1, period))
        let mod = date.timeIntervalSince1970.truncatingRemainder(dividingBy: safePeriod)
        let elapsed = mod < 0 ? mod + safePeriod : mod
        let remaining = safePeriod - elapsed
        return max(0.0, min(1.0, remaining / safePeriod))
    }

    /// Formats digits for crisp readability (e.g., `123456` -> `123 456`).
    public static func formattedCode(_ code: String) -> String {
        switch code.count {
        case 6:
            let mid = code.index(code.startIndex, offsetBy: 3)
            return "\(code[..<mid]) \(code[mid...])"
        case 7:
            let split = code.index(code.startIndex, offsetBy: 3)
            return "\(code[..<split]) \(code[split...])"
        case 8:
            let mid = code.index(code.startIndex, offsetBy: 4)
            return "\(code[..<mid]) \(code[mid...])"
        default:
            return code
        }
    }

    private static func computeHMAC(key: Data, message: Data, algorithm: OTPAlgorithm) -> [UInt8] {
        let symmetricKey = SymmetricKey(data: key)
        switch algorithm {
        case .sha1:
            let mac = HMAC<Insecure.SHA1>.authenticationCode(for: message, using: symmetricKey)
            return Array(mac)
        case .sha256:
            let mac = HMAC<SHA256>.authenticationCode(for: message, using: symmetricKey)
            return Array(mac)
        case .sha512:
            let mac = HMAC<SHA512>.authenticationCode(for: message, using: symmetricKey)
            return Array(mac)
        }
    }

    private static func pow10(_ exponent: Int) -> UInt32 {
        var result: UInt32 = 1
        for _ in 0..<max(0, exponent) {
            result *= 10
        }
        return result
    }
}
