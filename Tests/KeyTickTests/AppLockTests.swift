//
//  AppLockTests.swift
//  KeyTickTests
//

import XCTest
@testable import KeyTickCore

@MainActor
final class AppLockTests: XCTestCase {
    private var approve = true

    private let defaults = UserDefaults(suiteName: "KeyTickTests.\(UUID().uuidString)")!

    private func makeStore(_ secrets: any SecretStore = InMemorySecretStore()) -> AuthenticatorStore {
        AuthenticatorStore(secretStore: secrets, metadataStore: InMemoryAccountMetadataStore(), userDefaults: defaults)
    }

    private func makeLock(_ store: AuthenticatorStore) -> AppLock {
        AppLock(store: store, userDefaults: defaults) { [self] _ in approve }
    }

    func testOffByDefaultAndNeedsAuthenticationBothWays() async {
        let secrets = InMemorySecretStore()
        let lock = makeLock(makeStore(secrets))
        lock.lockNow()
        XCTAssertFalse(lock.isLocked)

        approve = false
        await lock.setEnabled(true)
        XCTAssertFalse(lock.isEnabled)
        approve = true
        await lock.setEnabled(true)
        XCTAssertTrue(lock.isEnabled)
        approve = false
        await lock.setEnabled(false)
        XCTAssertTrue(lock.isEnabled)

        // A relaunch starts locked.
        XCTAssertTrue(makeLock(makeStore(secrets)).isLocked)
    }

    func testLockSurvivesVaultChanges() async throws {
        let secrets = InMemorySecretStore()
        let store = makeStore(secrets)
        await makeLock(store).setEnabled(true)
        let account = try store.addAccount(issuer: "A", accountName: "", secretBase32: "JBSWY3DPEHPK3PXP")
        XCTAssertTrue(try secrets.load().isLockEnabled)
        store.deleteAccount(account)
        XCTAssertTrue(try secrets.load().isLockEnabled)
        store.deleteAllAccounts()
        XCTAssertTrue(try secrets.load().isLockEnabled)
    }

    /// Keychain access denied at launch, then allowed with "Try Again".
    func testLocksWhenVaultIsReadLater() throws {
        final class Gate: SecretStore, @unchecked Sendable {
            var isOpen = false
            func load() throws -> Vault {
                guard isOpen else { throw KeychainError.decodingFailed }
                return Vault(isLockEnabled: true)
            }
            func save(_ vault: Vault) throws {}
            func delete() throws {}
        }
        let gate = Gate()
        let store = makeStore(gate)
        let lock = makeLock(store)
        XCTAssertFalse(lock.isLocked)
        gate.isOpen = true
        store.reload()
        XCTAssertTrue(lock.isLocked)
    }

    func testLocksOnlyWhenLastWindowCloses() async {
        let lock = makeLock(makeStore())
        await lock.setEnabled(true)
        lock.delay = .immediately
        lock.setWindow("popover", visible: true)
        lock.setWindow("settings", visible: true)
        lock.setWindow("popover", visible: false)
        XCTAssertFalse(lock.isLocked)
        lock.setWindow("settings", visible: false)
        XCTAssertTrue(lock.isLocked)

        approve = false
        let refused = await lock.unlock()
        XCTAssertFalse(refused)
        XCTAssertTrue(lock.isLocked)
        approve = true
        let accepted = await lock.unlock()
        XCTAssertTrue(accepted)
        XCTAssertFalse(lock.isLocked)
    }

    func testLongDelayAndSleepOptionDoNotLockOnClose() async {
        let lock = makeLock(makeStore())
        await lock.setEnabled(true)
        for delay in [AutoLockDelay.fiveMinutes, .onSleep] {
            lock.delay = delay
            lock.setWindow("popover", visible: true)
            lock.setWindow("popover", visible: false)
            XCTAssertFalse(lock.isLocked)
        }
        lock.lockNow()
        XCTAssertTrue(lock.isLocked)
    }
}

final class UpdateInfoTests: XCTestCase {
    private func release(_ tag: String, _ url: String = "https://github.com/mahmutaunal/KeyTick/releases/tag/x") -> UpdateInfo? {
        UpdateInfo(releaseJSON: Data(#"{"tag_name":"\#(tag)","html_url":"\#(url)"}"#.utf8))
    }

    func testVersionComparison() {
        XCTAssertEqual(release("v1.10.0")?.isNewer(than: "1.9.3"), true)
        XCTAssertEqual(release("1.2.0")?.isNewer(than: "1.2"), false)
        XCTAssertEqual(release("1.1.9")?.isNewer(than: "1.2.0"), false)
        XCTAssertNil(release("nightly"))
        XCTAssertNil(UpdateInfo(releaseJSON: Data("{}".utf8)))
    }

    func testForeignLinksAreIgnored() {
        XCTAssertEqual(
            release("9.0", "https://github.com.evil.example/x")?.pageURL.absoluteString,
            "https://github.com/mahmutaunal/KeyTick/releases"
        )
    }
}
