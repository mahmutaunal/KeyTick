//
//  OrganizationTests.swift
//  KeyTickTests
//

import XCTest
@testable import KeyTickCore

@MainActor
final class OrganizationTests: XCTestCase {
    private struct FailingSecretStore: SecretStore {
        func loadAllSecrets() throws -> [UUID: String] { throw KeychainError.decodingFailed }
        func replaceAllSecrets(_ secrets: [UUID: String]) throws { XCTFail("Vault must not be overwritten") }
        func deleteAllSecrets() throws {}
    }

    private func makeStore(
        secrets: any SecretStore = InMemorySecretStore(),
        metadata: any AccountMetadataStore = InMemoryAccountMetadataStore()
    ) -> AuthenticatorStore {
        AuthenticatorStore(
            secretStore: secrets,
            metadataStore: metadata,
            userDefaults: UserDefaults(suiteName: "KeyTickTests.\(UUID().uuidString)")!
        )
    }

    private func seed(_ store: AuthenticatorStore, _ names: [String]) throws -> [OTPAccount] {
        try names.map { try store.addAccount(issuer: $0, accountName: "", secretBase32: "JBSWY3DPEHPK3PXP") }
    }

    private func titles(_ store: AuthenticatorStore) -> [String] { store.accounts.map(\.displayTitle) }

    func testMoveBeforeAnchorAndToEnd() throws {
        let store = makeStore()
        let a = try seed(store, ["A", "B", "C", "D"])
        store.moveAccounts([a[3].id], to: .ungrouped, before: a[1].id)
        XCTAssertEqual(titles(store), ["A", "D", "B", "C"])
        store.moveAccounts([a[0].id], to: .ungrouped)
        XCTAssertEqual(titles(store), ["D", "B", "C", "A"])
        // Multi-selection dropped on one of its own members keeps relative order.
        store.moveAccounts([a[1].id, a[0].id], to: .ungrouped, before: a[1].id)
        XCTAssertEqual(titles(store), ["D", "B", "A", "C"])
    }

    func testSectionsMatchFlatOrderAndGroupLifecycle() throws {
        let store = makeStore()
        let a = try seed(store, ["A", "B", "C", "D"])
        let work = try store.addGroup(name: " İş ")
        let home = try store.addGroup(name: "Ev")
        XCTAssertEqual(try store.addGroup(name: "ev").id, home.id)

        store.moveAccounts([a[2].id], to: .group(home.id))
        store.assignGroup(work.id, to: [a[1].id])
        store.moveAccounts([a[3].id], to: .pinned)

        XCTAssertEqual(store.sections().map(\.title), ["Sabitlenenler", "İş", "Ev", "Diğer"])
        XCTAssertEqual(store.sections().flatMap(\.accounts), store.accounts)
        XCTAssertEqual(titles(store), ["D", "B", "C", "A"])
        XCTAssertEqual(store.filteredAccounts(query: "ev").map(\.displayTitle), ["C"])

        store.moveGroup(home, by: -1)
        XCTAssertEqual(titles(store), ["D", "C", "B", "A"])

        store.deleteGroup(home)
        XCTAssertEqual(store.accounts.count, 4)
        XCTAssertEqual(store.sections().map(\.title), ["Sabitlenenler", "İş", "Diğer"])
    }

    func testStepMoveStaysInSectionAndSortCanBeUndone() throws {
        let store = makeStore()
        let a = try seed(store, ["C", "A", "B"])
        store.togglePin(a[0])
        let secondInSection = store.accounts[2]
        store.moveAccount(secondInSection, by: -1)
        XCTAssertEqual(titles(store), ["C", "B", "A"])
        XCTAssertFalse(store.canMove(store.accounts[1], by: -1))

        let before = store.accounts.map(\.id)
        store.sortAllAccounts(by: .title)
        XCTAssertEqual(titles(store), ["C", "A", "B"])
        store.restoreOrder(before)
        XCTAssertEqual(store.accounts.map(\.id), before)
    }

    func testCustomTitle() throws {
        let store = makeStore()
        let account = try store.addAccount(
            issuer: "GitHub", accountName: "me@x.com", secretBase32: "JBSWY3DPEHPK3PXP", customTitle: "Şirket Repo"
        )
        XCTAssertEqual(account.displayTitle, "Şirket Repo")
        XCTAssertEqual(account.displaySubtitle, "GitHub · me@x.com")
        XCTAssertEqual(store.filteredAccounts(query: "github").count, 1)
        XCTAssertEqual(store.filteredAccounts(query: "sirket").count, 1)
    }

    func testUnreadableVaultIsNeverOverwritten() {
        let store = makeStore(secrets: FailingSecretStore())
        XCTAssertFalse(store.isVaultLoaded)
        XCTAssertThrowsError(try store.addAccount(issuer: "X", accountName: "", secretBase32: "JBSWY3DPEHPK3PXP"))
    }

    func testFileRepositoryReadsVersion1FilesAndPersistsGroups() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("accounts.json")
        // Exact shape written by KeyTick 1.0.0.
        try Data("""
        [{"accountName":"a@b.c","algorithm":"SHA1","createdAt":"2026-12-29T10:00:00Z","digits":6,
          "id":"3F2504E0-4F89-11D3-9A0C-0305E82C3301","isPinned":true,"issuer":"GitHub","period":30,"sortOrder":0}]
        """.utf8).write(to: file)

        let repository = FileAccountRepository(fileURL: file)
        let store = makeStore(metadata: repository)
        XCTAssertEqual(store.accounts.first?.issuer, "GitHub")
        let group = try store.addGroup(name: "İş")
        store.assignGroup(group.id, to: Set(store.accounts.map(\.id)))

        let reopened = makeStore(metadata: repository)
        XCTAssertEqual(reopened.groups, [group])
        XCTAssertEqual(reopened.accounts.first?.groupID, group.id)
    }
}
