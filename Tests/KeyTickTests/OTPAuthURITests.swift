//
//  OTPAuthURITests.swift
//  KeyTickTests
//

import XCTest
@testable import KeyTickCore

final class OTPAuthURITests: XCTestCase {
    func testParseStandardURI() throws {
        let uri = "otpauth://totp/GitHub:alp@alpware.studio?secret=JBSWY3DPEHPK3PXP&issuer=GitHub&algorithm=SHA256&digits=8&period=60"
        let entry = try OTPAuthURI.parse(uri)
        XCTAssertEqual(entry.issuer, "GitHub")
        XCTAssertEqual(entry.accountName, "alp@alpware.studio")
        XCTAssertEqual(entry.secretBase32, "JBSWY3DPEHPK3PXP")
        XCTAssertEqual(entry.algorithm, .sha256)
        XCTAssertEqual(entry.digits, 8)
        XCTAssertEqual(entry.period, 60)
        XCTAssertEqual(entry.status, .ready)
    }

    func testParseWithoutIssuerQueryParamUsesLabelPrefix() throws {
        let uri = "otpauth://totp/Acme%20Corp:user%40acme.com?secret=GEZDGNBVGY3TQOJQ"
        let entry = try OTPAuthURI.parse(uri)
        XCTAssertEqual(entry.issuer, "Acme Corp")
        XCTAssertEqual(entry.accountName, "user@acme.com")
        XCTAssertEqual(entry.algorithm, .sha1)
        XCTAssertEqual(entry.digits, 6)
        XCTAssertEqual(entry.period, 30)
    }

    func testRejectsHOTP() {
        let uri = "otpauth://hotp/Example:user?secret=JBSWY3DPEHPK3PXP&counter=0"
        XCTAssertThrowsError(try OTPAuthURI.parse(uri)) { error in
            XCTAssertEqual(error as? OTPAuthURIError, .unsupportedType("hotp"))
        }
    }

    func testMakeURIRoundTrip() throws {
        let account = OTPAccount(
            issuer: "Proton",
            accountName: "alp@proton.me",
            algorithm: .sha256,
            digits: 6,
            period: 30
        )
        let uri = OTPAuthURI.makeURI(for: account, secretBase32: "JBSWY3DPEHPK3PXP")
        let parsed = try OTPAuthURI.parse(uri)
        XCTAssertEqual(parsed.issuer, "Proton")
        XCTAssertEqual(parsed.accountName, "alp@proton.me")
        XCTAssertEqual(parsed.secretBase32, "JBSWY3DPEHPK3PXP")
        XCTAssertEqual(parsed.algorithm, .sha256)
    }
}
