//
//  ExportAuthorizer.swift
//  KeyTick
//
//  Asks for Touch ID or the Mac password before secrets leave the Keychain.
//  AlpWare Studio — © 2026
//

import Foundation
import LocalAuthentication

@MainActor
final class ExportAuthorizer {
    static let shared = ExportAuthorizer()

    private static let gracePeriod: TimeInterval = 120
    private var lastSuccess: Date?

    /// Returns false when the user cancels or fails authentication.
    func authorize() async -> Bool {
        #if DEBUG
        if DemoMode.isEnabled { return true }
        #endif
        if let lastSuccess, Date().timeIntervalSince(lastSuccess) < Self.gracePeriod { return true }

        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // Only a Mac without a login password has nothing to ask for.
            return error?.code == LAError.passcodeNotSet.rawValue
        }
        let success = (try? await context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: "2FA gizli anahtarlarını dışa aktarmak"
        )) ?? false
        if success { lastSuccess = Date() }
        return success
    }
}
