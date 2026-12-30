//
//  AppLock.swift
//  KeyTick
//
//  Optional Touch ID / password lock for the user interface. Secrets are protected
//  by Keychain either way; this keeps someone at an unlocked Mac from reading codes.
//  AlpWare Studio — © 2026
//

import Combine
import Foundation

public enum AutoLockDelay: Int, CaseIterable, Identifiable, Sendable {
    case immediately = 0
    case oneMinute = 60
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case onSleep = -1

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .immediately: return String(localized: "Immediately")
        case .oneMinute: return String(localized: "After 1 minute")
        case .fiveMinutes: return String(localized: "After 5 minutes")
        case .fifteenMinutes: return String(localized: "After 15 minutes")
        case .onSleep: return String(localized: "When the Mac locks")
        }
    }
}

@MainActor
public final class AppLock: ObservableObject {
    @Published public private(set) var isEnabled = false
    @Published public private(set) var isLocked = false
    @Published public private(set) var isAuthenticating = false
    @Published public var delay: AutoLockDelay {
        didSet { userDefaults.set(delay.rawValue, forKey: Keys.delay) }
    }

    private enum Keys {
        static let delay = "keytick.lock.delay"
    }

    private let store: AuthenticatorStore
    private let userDefaults: UserDefaults
    private var subscription: AnyCancellable?
    private let authenticate: @MainActor (_ reason: String) async -> Bool
    private var visibleWindows: Set<String> = []
    private var pendingLock: Task<Void, Never>?

    public init(
        store: AuthenticatorStore,
        userDefaults: UserDefaults = .standard,
        authenticate: @escaping @MainActor (_ reason: String) async -> Bool
    ) {
        self.store = store
        self.userDefaults = userDefaults
        self.authenticate = authenticate
        delay = (userDefaults.object(forKey: Keys.delay) as? Int).flatMap(AutoLockDelay.init(rawValue:)) ?? .oneMinute
        // Also covers a vault that could only be read on a later attempt.
        subscription = store.$isLockEnabled.removeDuplicates().sink { [weak self] enabled in
            self?.isEnabled = enabled
            self?.isLocked = enabled
        }
    }

    /// Both directions ask for authentication: turning it on proves it works on this Mac,
    /// turning it off must not be possible for a passer-by.
    public func setEnabled(_ enabled: Bool) async {
        guard enabled != isEnabled else { return }
        let reason = enabled
            ? String(localized: "turn on the KeyTick lock")
            : String(localized: "turn off the KeyTick lock")
        guard await runAuthentication(reason) else { return }
        do {
            try store.setLockEnabled(enabled)
            isLocked = false
        } catch {
            store.lastErrorMessage = error.localizedDescription
        }
    }

    @discardableResult
    public func unlock() async -> Bool {
        guard isLocked else { return true }
        guard await runAuthentication(String(localized: "show your 2FA codes")) else { return false }
        isLocked = false
        // The system dialog may have closed the popover; do not stay open forever if it never returns.
        if visibleWindows.isEmpty { scheduleLock(after: max(10, TimeInterval(delay.rawValue))) }
        return true
    }

    public func lockNow() {
        guard isEnabled else { return }
        pendingLock?.cancel()
        isLocked = true
    }

    /// Windows report when they appear and disappear; the countdown starts once none is visible.
    public func setWindow(_ id: String, visible: Bool) {
        if visible {
            visibleWindows.insert(id)
            pendingLock?.cancel()
            pendingLock = nil
            return
        }
        guard visibleWindows.remove(id) != nil, visibleWindows.isEmpty, !isAuthenticating else { return }
        switch delay {
        case .immediately: lockNow()
        case .onSleep: break
        default: scheduleLock(after: TimeInterval(delay.rawValue))
        }
    }

    private func scheduleLock(after seconds: TimeInterval) {
        guard isEnabled, delay != .onSleep else { return }
        pendingLock?.cancel()
        pendingLock = Task { [weak self] in
            // The continuous clock keeps counting while the Mac sleeps.
            try? await Task.sleep(for: .seconds(seconds), clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.lockNow()
        }
    }

    private func runAuthentication(_ reason: String) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }
        return await authenticate(reason)
    }
}
