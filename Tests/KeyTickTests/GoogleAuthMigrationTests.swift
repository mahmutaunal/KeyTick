//
//  GoogleAuthMigrationTests.swift
//  KeyTickTests
//

import XCTest
@testable import KeyTickCore

final class GoogleAuthMigrationTests: XCTestCase {
    private func makeVarint(_ value: UInt64) -> Data {
        var v = value
        var data = Data()
        repeat {
            var byte = UInt8(v & 0x7F)
            v >>= 7
            if v != 0 { byte |= 0x80 }
            data.append(byte)
        } while v != 0
        return data
    }

    private func lengthDelimited(field: Int, bytes: Data) -> Data {
        var out = makeVarint(UInt64((field << 3) | 2))
        out.append(makeVarint(UInt64(bytes.count)))
        out.append(bytes)
        return out
    }

    private func varintField(field: Int, value: UInt64) -> Data {
        var out = makeVarint(UInt64((field << 3) | 0))
        out.append(makeVarint(value))
        return out
    }

    private func makeOtpMessage(
        secret: Data,
        name: String,
        issuer: String,
        algorithm: UInt64,
        digits: UInt64,
        type: UInt64
    ) -> Data {
        var msg = Data()
        msg.append(lengthDelimited(field: 1, bytes: secret))
        msg.append(lengthDelimited(field: 2, bytes: Data(name.utf8)))
        msg.append(lengthDelimited(field: 3, bytes: Data(issuer.utf8)))
        msg.append(varintField(field: 4, value: algorithm))
        msg.append(varintField(field: 5, value: digits))
        msg.append(varintField(field: 6, value: type))
        return msg
    }

    func testDecodeBatchMigrationURI() throws {
        let secret1 = Data("12345678901234567890".utf8)
        let secret2 = Data("ABCDEFGHIJ".utf8)
        let secret3 = Data("0987654321".utf8)

        var payload = Data()
        // TOTP SHA1 6-digit
        payload.append(lengthDelimited(field: 1, bytes: makeOtpMessage(
            secret: secret1,
            name: "GitHub:alp@example.com",
            issuer: "GitHub",
            algorithm: 1,
            digits: 1,
            type: 2
        )))
        // TOTP SHA256 8-digit
        payload.append(lengthDelimited(field: 1, bytes: makeOtpMessage(
            secret: secret2,
            name: "admin@cloudflare.com",
            issuer: "Cloudflare",
            algorithm: 2,
            digits: 2,
            type: 2
        )))
        // HOTP (should be skipped)
        payload.append(lengthDelimited(field: 1, bytes: makeOtpMessage(
            secret: secret3,
            name: "Legacy",
            issuer: "OldBank",
            algorithm: 1,
            digits: 1,
            type: 1
        )))

        let urlSafeBase64 = payload.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")

        let uri = "otpauth-migration://offline?data=\(urlSafeBase64)"
        let entries = try GoogleAuthMigrationDecoder.decode(uri: uri)

        XCTAssertEqual(entries.count, 3)

        XCTAssertEqual(entries[0].issuer, "GitHub")
        XCTAssertEqual(entries[0].accountName, "alp@example.com")
        XCTAssertEqual(entries[0].secretBase32, Base32.encode(secret1))
        XCTAssertEqual(entries[0].algorithm, .sha1)
        XCTAssertEqual(entries[0].digits, 6)
        XCTAssertEqual(entries[0].status, .ready)

        XCTAssertEqual(entries[1].issuer, "Cloudflare")
        XCTAssertEqual(entries[1].accountName, "admin@cloudflare.com")
        XCTAssertEqual(entries[1].algorithm, .sha256)
        XCTAssertEqual(entries[1].digits, 8)
        XCTAssertEqual(entries[1].status, .ready)

        if case .skipped = entries[2].status {
            XCTAssertFalse(entries[2].isSelected)
        } else {
            XCTFail("Expected HOTP entry to be skipped")
        }
    }

    func testInvalidBase64Throws() {
        let uri = "otpauth-migration://offline?data=***invalid***"
        XCTAssertThrowsError(try GoogleAuthMigrationDecoder.decode(uri: uri))
    }

    /// Two huge part counts used to overflow the total and crash the app.
    func testAbsurdPartCountIsIgnored() {
        var session = QRScanSession()
        for id: UInt8 in [1, 2] {
            let entry: [UInt8] = [0x0A, 5, 0x0A, 3, 1, 2, id]
            let size = [0x18] + [UInt8](repeating: 0xFF, count: 8) + [0x7F]
            let data = Data(entry + size + [0x28, id]).base64EncodedString()
                .addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
            XCTAssertEqual(session.ingest("otpauth-migration://offline?data=\(data)"), .unsupported)
        }
        XCTAssertEqual(session.totalParts, 0)
    }
}
