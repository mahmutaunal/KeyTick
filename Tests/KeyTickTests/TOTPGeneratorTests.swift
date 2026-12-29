//
//  TOTPGeneratorTests.swift
//  KeyTickTests
//

import XCTest
@testable import KeyTickCore

final class TOTPGeneratorTests: XCTestCase {
    // Official RFC 6238 Appendix B test vectors.
    func testRFC6238SHA1Vectors() {
        let secret = Data("12345678901234567890".utf8)
        let cases: [(TimeInterval, String)] = [
            (59, "94287082"),
            (1111111109, "07081804"),
            (1111111111, "14050471"),
            (1234567890, "89005924"),
            (2000000000, "69279037"),
            (20000000000, "65353130")
        ]
        for (timestamp, expected) in cases {
            let code = TOTPGenerator.generateCode(
                secret: secret,
                at: Date(timeIntervalSince1970: timestamp),
                period: 30,
                digits: 8,
                algorithm: .sha1
            )
            XCTAssertEqual(code, expected, "SHA-1 mismatch at t=\(timestamp)")
        }
    }

    func testRFC6238SHA256Vector() {
        let secret = Data("12345678901234567890123456789012".utf8)
        let code = TOTPGenerator.generateCode(
            secret: secret,
            at: Date(timeIntervalSince1970: 1234567890),
            period: 30,
            digits: 8,
            algorithm: .sha256
        )
        XCTAssertEqual(code, "91819424")
    }

    func testRFC6238SHA512Vector() {
        let secret = Data("1234567890123456789012345678901234567890123456789012345678901234".utf8)
        let code = TOTPGenerator.generateCode(
            secret: secret,
            at: Date(timeIntervalSince1970: 1234567890),
            period: 30,
            digits: 8,
            algorithm: .sha512
        )
        XCTAssertEqual(code, "93441116")
    }

    func testSixDigitPaddingAndFormatting() {
        let secret = Data("12345678901234567890".utf8)
        let code6 = TOTPGenerator.generateCode(
            secret: secret,
            at: Date(timeIntervalSince1970: 1111111109),
            period: 30,
            digits: 6,
            algorithm: .sha1
        )
        XCTAssertEqual(code6, "081804")
        XCTAssertEqual(TOTPGenerator.formattedCode(code6), "081 804")
        XCTAssertEqual(TOTPGenerator.formattedCode("12345678"), "1234 5678")
    }

    func testRemainingSecondsAndFraction() {
        XCTAssertEqual(TOTPGenerator.remainingSeconds(at: Date(timeIntervalSince1970: 0), period: 30), 30)
        XCTAssertEqual(TOTPGenerator.remainingSeconds(at: Date(timeIntervalSince1970: 29), period: 30), 1)
        XCTAssertEqual(TOTPGenerator.remainingFraction(at: Date(timeIntervalSince1970: 15), period: 30), 0.5, accuracy: 0.001)
    }
}
