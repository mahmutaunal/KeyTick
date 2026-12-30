//
//  ImportParserTests.swift
//  KeyTickTests
//

import XCTest
@testable import KeyTickCore

final class ImportParserTests: XCTestCase {
    func testEnteAuthTextFormatWithCommentsAndDuplicates() {
        let text = """
        # Ente Auth export
        otpauth://totp/GitHub:alp@alpware.studio?secret=JBSWY3DPEHPK3PXP&issuer=GitHub
        otpauth://totp/GitLab:alp@alpware.studio?secret=GEZDGNBVGY3TQOJQ&issuer=GitLab
        otpauth://totp/GitHub:alp@alpware.studio?secret=JBSWY3DPEHPK3PXP&issuer=GitHub
        otpauth://hotp/Legacy:user?secret=JBSWY3DPEHPK3PXP&counter=5
        """

        let result = ImportParser.parseText(text, sourceLabel: "ente.txt")
        XCTAssertEqual(result.entries.count, 4)
        XCTAssertEqual(result.readyCount, 2)
        XCTAssertEqual(result.duplicateCount, 1)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertEqual(result.invalidCount, 0)
    }

    func testJSONExportFormat() {
        let json = """
        {
          "items": [
            { "issuer": "Vercel", "account": "dev@alpware.studio", "secret": "JBSWY3DPEHPK3PXP", "digits": 6, "period": 30 },
            { "uri": "otpauth://totp/Linear:alp?secret=GEZDGNBVGY3TQOJQ&issuer=Linear" }
          ]
        }
        """
        let result = ImportParser.parseText(json, sourceLabel: "backup.json")
        XCTAssertEqual(result.readyCount, 2)
        XCTAssertEqual(result.entries[0].issuer, "Vercel")
        XCTAssertEqual(result.entries[1].issuer, "Linear")
    }

    /// Importing these with other values would silently produce wrong codes.
    func testUnsupportedParametersAreRejected() {
        for extra in [#""algorithm":"MD5""#, #""digits":10"#, #""digits":"5""#, #""period":300"#] {
            let result = ImportParser.parseText(#"[{"issuer":"X","secret":"JBSWY3DPEHPK3PXP",\#(extra)}]"#)
            XCTAssertEqual(result.invalidCount, 1, extra)
        }
        let valid = ImportParser.parseText(#"[{"issuer":"X","secret":"JBSWY3DPEHPK3PXP","algorithm":"SHA256","digits":"8","period":60}]"#)
        XCTAssertEqual(valid.entries.first.map { [$0.digits, $0.period] }, [8, 60])
        XCTAssertEqual(valid.entries.first?.algorithm, .sha256)
    }

    func testDeduplicatesAgainstExistingVault() {
        let existing: Set<DuplicateSignature> = [
            DuplicateSignature(secretBase32: "JBSWY3DPEHPK3PXP", issuer: "GitHub", accountName: "alp")
        ]
        let text = "otpauth://totp/GitHub:alp?secret=jbsw%20y3dp%20ehpk%203pxp&issuer=GitHub"
        let result = ImportParser.parseText(text, existingSignatures: existing)
        XCTAssertEqual(result.duplicateCount, 1)
        XCTAssertFalse(result.entries[0].isSelected)
    }
}
