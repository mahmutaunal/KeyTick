//
//  ClipboardServiceTests.swift
//  KeyTickTests
//

import AppKit
import XCTest
@testable import KeyTickCore

@MainActor
final class ClipboardServiceTests: XCTestCase {
    func testClearsOnlyItsOwnContent() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let clipboard = ClipboardService(pasteboard: pasteboard)

        clipboard.copySensitive("123456", autoClearAfter: 30)
        XCTAssertEqual(pasteboard.string(forType: .string), "123456")
        // Quitting must not leave the code behind.
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
        XCTAssertNil(pasteboard.string(forType: .string))

        clipboard.copySensitive("123456", autoClearAfter: 30)
        pasteboard.clearContents()
        pasteboard.setString("something else", forType: .string)
        clipboard.clearIfUnchanged()
        XCTAssertEqual(pasteboard.string(forType: .string), "something else")
    }
}
