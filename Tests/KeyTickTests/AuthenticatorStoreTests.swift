//
//  AuthenticatorStoreTests.swift
//  KeyTickTests
//

import XCTest
@testable import KeyTickCore

@MainActor
final class AuthenticatorStoreTests: XCTestCase {
    private func makeStore() -> (AuthenticatorStore, InMemorySecretStore, InMemoryAccountMetadataStore) {
        let secrets = InMemorySecretStore()
        let metadata = InMemoryAccountMetadataStore()
        let defaultsName = "KeyTickTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsName)!
        let store = AuthenticatorStore(
            secretStore: secrets,
            metadataStore: metadata,
            userDefaults: defaults
        )
        return (store, secrets, metadata)
    }

    func testAddGenerateSearchPinDelete() throws {
        let (store, secrets, _) = makeStore()

        let github = try store.addAccount(
            issuer: "GitHub",
            accountName: "alp@alpware.studio",
            secretBase32: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
            algorithm: .sha1,
            digits: 8,
            period: 30
        )
        let cloudflare = try store.addAccount(
            issuer: "Cloudflare",
            accountName: "ops@alpware.studio",
            secretBase32: "JBSWY3DPEHPK3PXP"
        )

        XCTAssertEqual(store.accounts.count, 2)
        XCTAssertEqual(try secrets.loadAllSecrets().count, 2)
        XCTAssertEqual(store.code(for: github, at: Date(timeIntervalSince1970: 59)), "94287082")

        // Search
        XCTAssertEqual(store.filteredAccounts(query: "cloud").map(\.id), [cloudflare.id])
        XCTAssertEqual(store.filteredAccounts(query: "ops").map(\.id), [cloudflare.id])

        // Pin moves Cloudflare above GitHub
        store.togglePin(cloudflare)
        XCTAssertEqual(store.accounts.first?.id, cloudflare.id)

        // Delete removes both metadata and secret
        store.deleteAccount(github)
        XCTAssertEqual(store.accounts.count, 1)
        XCTAssertEqual(try secrets.loadAllSecrets().count, 1)
    }

    func testBulkImportAndExportRoundTrip() throws {
        let (store, _, _) = makeStore()
        let batch = ImportParser.parseText("""
        otpauth://totp/Apple:alp@icloud.com?secret=JBSWY3DPEHPK3PXP&issuer=Apple
        otpauth://totp/AWS:root@alpware.studio?secret=GEZDGNBVGY3TQOJQ&issuer=AWS&digits=6&period=30
        """)

        let imported = try store.importEntries(batch.entries)
        XCTAssertEqual(imported, 2)
        XCTAssertEqual(store.accounts.count, 2)

        let exportedText = store.exportAsOTPAuthText()
        let reParsed = ImportParser.parseText(exportedText, existingSignatures: store.duplicateSignatures)
        XCTAssertEqual(reParsed.readyCount, 0)
        XCTAssertEqual(reParsed.duplicateCount, 2)
    }
}
