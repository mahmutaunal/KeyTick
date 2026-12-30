//
//  DeviceAuthenticator.swift
//  KeyTick
//
//  Touch ID, Apple Watch or the Mac password.
//  AlpWare Studio — © 2026
//

import Foundation
import LocalAuthentication

@MainActor
enum DeviceAuthenticator {
    private static let gracePeriod: TimeInterval = 120
    private static var lastSecretAccess: Date?

    /// Returns false when the user cancels or fails authentication.
    static func authenticate(reason: String) async -> Bool {
        #if DEBUG
        if DemoMode.isEnabled { return true }
        #endif
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // Only a Mac without a login password has nothing to ask for.
            return error?.code == LAError.passcodeNotSet.rawValue
        }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }

    /// Required before a secret key leaves the app. One success covers the next two minutes.
    static func authorizeSecretAccess() async -> Bool {
        if let lastSecretAccess, Date().timeIntervalSince(lastSecretAccess) < gracePeriod { return true }
        guard await authenticate(reason: String(localized: "access your 2FA secret keys")) else { return false }
        lastSecretAccess = Date()
        return true
    }

    static func forgetSecretAccess() {
        lastSecretAccess = nil
    }
}
