//
//  ExportTests.swift
//  KeyTickTests
//

import CoreImage
import XCTest
@testable import KeyTickCore

@MainActor
final class ExportTests: XCTestCase {
    private func makeStore() -> AuthenticatorStore {
        AuthenticatorStore(
            secretStore: InMemorySecretStore(),
            metadataStore: InMemoryAccountMetadataStore(),
            userDefaults: UserDefaults(suiteName: "KeyTickTests.\(UUID().uuidString)")!
        )
    }

    private func items(_ count: Int) -> [ExportItem] {
        (0..<count).map { index in
            ExportItem(
                account: OTPAccount(
                    issuer: "Servis \(index)",
                    accountName: index == 0 ? "" : "kullanıcı+\(index)@example.com",
                    algorithm: index % 2 == 0 ? .sha1 : .sha256,
                    digits: index % 3 == 0 ? 8 : 6
                ),
                secretBase32: Base32.encode(Data("secret-number-\(index)-ÿþ".utf8))
            )
        }
    }

    /// Encoder → QR image → detector → scan session → parser.
    func testGoogleExportRoundTripThroughQRImages() throws {
        let source = items(23)
        let uris = GoogleAuthMigrationEncoder.makeURIs(for: source, batchID: 77)
        XCTAssertEqual(uris.count, 3)

        var session = QRScanSession()
        for (index, uri) in uris.enumerated() {
            XCTAssertFalse(session.isGoogleExportComplete)
            let image = try XCTUnwrap(QRCodeGenerator.makeImage(for: uri))
            let detected = QRCodeScanner.detectQRCodes(in: image)
            XCTAssertEqual(detected, [uri])
            XCTAssertEqual(session.ingest(detected[0]), .added)
            XCTAssertEqual(session.ingest(detected[0]), .alreadyScanned)
            XCTAssertEqual(session.scannedParts, index + 1)
            XCTAssertEqual(session.totalParts, 3)
        }
        XCTAssertTrue(session.isGoogleExportComplete)
        XCTAssertEqual(session.accountCount, 23)

        let known = Set(source.map {
            DuplicateSignature(secretBase32: $0.secretBase32, issuer: $0.account.issuer, accountName: $0.account.accountName)
        })
        let parsed = ImportParser.parsePayloads(session.payloads)
        XCTAssertEqual(parsed.readyCount, 23)
        XCTAssertEqual(parsed.entries.map(\.algorithm), source.map(\.account.algorithm))
        XCTAssertEqual(parsed.entries.map(\.digits), source.map(\.account.digits))
        XCTAssertEqual(ImportParser.parsePayloads(session.payloads, existingSignatures: known).duplicateCount, 23)
    }

    /// A full 10-account code as a webcam sees it: small in a 1080p frame, tilted, soft and dim.
    func testDenseCodeIsReadFromSimulatedCameraFrame() throws {
        let uri = GoogleAuthMigrationEncoder.makeURIs(for: items(10), batchID: 1)[0]
        let code = CIImage(cgImage: try XCTUnwrap(QRCodeGenerator.makeImage(for: uri)))
        let scale = 640 / code.extent.width
        let frame = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let scene = code
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: 700, y: 180).rotated(by: 0.1))
            .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": 1.0])
            .applyingFilter("CIColorControls", parameters: ["inputContrast": 0.6, "inputBrightness": -0.1])
            .composited(over: CIImage(color: .gray))
            .cropped(to: frame)

        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_32BGRA, nil, &buffer)
        let pixelBuffer = try XCTUnwrap(buffer)
        CIContext().render(scene, to: pixelBuffer)
        XCTAssertEqual(QRCodeScanner.detectQRCodes(in: pixelBuffer), [uri])
    }

    func testGoogleExportSkipsUnsupportedParameters() {
        XCTAssertFalse(GoogleAuthMigrationEncoder.supports(OTPAccount(issuer: "A", period: 60)))
        XCTAssertFalse(GoogleAuthMigrationEncoder.supports(OTPAccount(issuer: "A", digits: 7)))
        XCTAssertTrue(GoogleAuthMigrationEncoder.supports(OTPAccount(issuer: "A", digits: 8)))
    }

    func testScanSessionStandaloneAndUnsupported() {
        var session = QRScanSession()
        XCTAssertEqual(session.ingest("https://example.com"), .unsupported)
        XCTAssertEqual(session.ingest("otpauth-migration://offline?data=AAAA"), .unsupported)
        XCTAssertEqual(session.ingest("otpauth://totp/A?secret=JBSWY3DPEHPK3PXP"), .added)
        XCTAssertFalse(session.isGoogleExportComplete)
        XCTAssertEqual(session.accountCount, 1)
    }

    func testEncryptedBackupRestoresOrganization() throws {
        let store = makeStore()
        let group = try store.addGroup(name: "İş", colorIndex: 4)
        let first = try store.addAccount(
            issuer: "GitHub", accountName: "a@b.c", secretBase32: "JBSWY3DPEHPK3PXP",
            digits: 7, period: 60, customTitle: "Depo", groupID: group.id
        )
        try store.addAccount(issuer: "AWS", accountName: "", secretBase32: "GEZDGNBVGY3TQOJQ")
        store.togglePin(first)

        let data = try EncryptedBackup.encrypt(store.exportItems(), password: "doğru parola")
        XCTAssertTrue(EncryptedBackup.isBackup(data))
        XCTAssertNil(String(decoding: data, as: UTF8.self).range(of: "GitHub"))
        XCTAssertThrowsError(try EncryptedBackup.decrypt(data, password: "yanlış")) {
            XCTAssertEqual($0 as? EncryptedBackupError, .wrongPassword)
        }

        let restored = makeStore()
        XCTAssertEqual(try restored.importEntries(EncryptedBackup.decrypt(data, password: "doğru parola").entries), 2)
        let account = try XCTUnwrap(restored.accounts.first)
        XCTAssertEqual(account.displayTitle, "Depo")
        XCTAssertTrue(account.isPinned)
        XCTAssertEqual(account.digits, 7)
        XCTAssertEqual(account.period, 60)
        XCTAssertEqual(restored.group(for: account)?.name, "İş")
        XCTAssertEqual(restored.group(for: account)?.colorIndex, 4)
        XCTAssertEqual(restored.accounts.map(\.issuer), ["GitHub", "AWS"])
    }
}
