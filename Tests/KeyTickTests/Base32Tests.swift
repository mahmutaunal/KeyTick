//
//  Base32Tests.swift
//  KeyTickTests
//

import XCTest
@testable import KeyTickCore

final class Base32Tests: XCTestCase {
    func testRFC4648DecodeVectors() throws {
        XCTAssertEqual(String(data: try Base32.decode("MY======"), encoding: .ascii), "f")
        XCTAssertEqual(String(data: try Base32.decode("MZXQ===="), encoding: .ascii), "fo")
        XCTAssertEqual(String(data: try Base32.decode("MZXW6==="), encoding: .ascii), "foo")
        XCTAssertEqual(String(data: try Base32.decode("MZXW6YQ="), encoding: .ascii), "foob")
        XCTAssertEqual(String(data: try Base32.decode("MZXW6YTB"), encoding: .ascii), "fooba")
        XCTAssertEqual(String(data: try Base32.decode("MZXW6YTBOI======"), encoding: .ascii), "foobar")
    }

    func testWhitespaceHyphenAndLowercaseNormalization() throws {
        let decoded = try Base32.decode("jbsw-y3dp ehpk 3pxp===")
        let expected = Data([0x48, 0x65, 0x6C, 0x6C, 0x6F, 0x21, 0xDE, 0xAD, 0xBE, 0xEF])
        XCTAssertEqual(decoded, expected)
    }

    func testEncodeRoundTrip() throws {
        let original = Data("12345678901234567890".utf8)
        let encoded = Base32.encode(original, includePadding: false)
        XCTAssertEqual(encoded, "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ")
        XCTAssertEqual(try Base32.decode(encoded), original)
    }

    func testInvalidCharactersThrow() {
        XCTAssertThrowsError(try Base32.decode("JBSWY018")) { error in
            XCTAssertEqual(error as? Base32Error, .invalidCharacter("0"))
        }
        XCTAssertThrowsError(try Base32.decode("   ")) { error in
            XCTAssertEqual(error as? Base32Error, .emptyInput)
        }
    }
}
