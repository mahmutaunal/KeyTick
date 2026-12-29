//
//  Base32.swift
//  KeyTick
//
//  RFC 4648 Base32 encoder/decoder.
//  AlpWare Studio — © 2026
//

import Foundation

public enum Base32Error: LocalizedError, Equatable, Sendable {
    case emptyInput
    case invalidCharacter(Character)
    case malformedPadding

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "Gizli anahtar boş olamaz."
        case .invalidCharacter(let character):
            return "Base32 gizli anahtarında geçersiz karakter: '\(character)'."
        case .malformedPadding:
            return "Base32 gizli anahtarının biçimi geçersiz."
        }
    }
}

public enum Base32 {
    private static let alphabet: [Character] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    private static let lookupTable: [UInt8: UInt8] = {
        var table: [UInt8: UInt8] = [:]
        for (index, char) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567".utf8.enumerated() {
            table[char] = UInt8(index)
        }
        return table
    }()

    /// Strips whitespace, hyphens, padding and uppercases the Base32 string.
    public static func normalize(_ input: String) -> String {
        input
            .uppercased()
            .filter { !$0.isWhitespace && $0 != "-" && $0 != "=" }
    }

    public static func decode(_ input: String) throws -> Data {
        let cleaned = normalize(input)
        guard !cleaned.isEmpty else {
            throw Base32Error.emptyInput
        }

        var output = Data()
        output.reserveCapacity((cleaned.utf8.count * 5) / 8)

        var buffer: UInt32 = 0
        var bitsLeft = 0

        for char in cleaned {
            guard let ascii = char.asciiValue, let value = lookupTable[ascii] else {
                throw Base32Error.invalidCharacter(char)
            }
            buffer = (buffer << 5) | UInt32(value)
            bitsLeft += 5

            if bitsLeft >= 8 {
                bitsLeft -= 8
                let byte = UInt8((buffer >> bitsLeft) & 0xFF)
                output.append(byte)
            }
        }

        guard !output.isEmpty else {
            throw Base32Error.malformedPadding
        }

        return output
    }

    public static func encode(_ data: Data, includePadding: Bool = false) -> String {
        guard !data.isEmpty else { return "" }

        var result = ""
        result.reserveCapacity(((data.count * 8) + 4) / 5)

        var buffer: UInt32 = 0
        var bitsLeft = 0

        for byte in data {
            buffer = (buffer << 8) | UInt32(byte)
            bitsLeft += 8

            while bitsLeft >= 5 {
                bitsLeft -= 5
                let index = Int((buffer >> bitsLeft) & 0x1F)
                result.append(alphabet[index])
            }
        }

        if bitsLeft > 0 {
            let index = Int((buffer << (5 - bitsLeft)) & 0x1F)
            result.append(alphabet[index])
        }

        if includePadding {
            let remainder = result.count % 8
            if remainder != 0 {
                result.append(String(repeating: "=", count: 8 - remainder))
            }
        }

        return result
    }
}
