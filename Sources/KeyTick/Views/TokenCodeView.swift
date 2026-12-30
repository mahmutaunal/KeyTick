//
//  TokenCodeView.swift
//  KeyTick
//
//  The only part of the popover that changes every second. Keeping the clock
//  here means a tick redraws codes and rings, never the rows, glass or menus.
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

/// One-second clock shared by all rows. It only runs while the popover is on screen.
@MainActor
final class PopoverClock: ObservableObject {
    @Published private(set) var now = Date()
    private var ticker: Task<Void, Never>?

    func setRunning(_ running: Bool) {
        guard running != (ticker != nil) else { return }
        ticker?.cancel()
        ticker = nil
        guard running else { return }

        now = Date()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                // Wake just after each whole second, so the numbers change on time.
                let untilNextSecond = 1 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1)
                try? await Task.sleep(for: .seconds(untilNextSecond + 0.005))
                guard !Task.isCancelled else { return }
                self?.now = Date()
            }
        }
    }
}

struct TokenCodeView: View {
    let store: AuthenticatorStore
    @ObservedObject var clock: PopoverClock
    let account: OTPAccount
    let showSecondsInRing: Bool

    var body: some View {
        let code = store.code(for: account, at: clock.now)
        let remaining = TOTPGenerator.remainingSeconds(at: clock.now, period: account.period)

        HStack(spacing: 10) {
            Text(code.map(TOTPGenerator.formattedCode) ?? "••• •••")
                .font(.system(size: 18.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .tracking(0.3)
                .foregroundStyle(remaining <= 5 ? Color(red: 1.0, green: 0.30, blue: 0.36) : Color.primary)

            CountdownRingView(
                fraction: Double(remaining) / Double(max(1, account.period)),
                remainingSeconds: remaining,
                showNumber: showSecondsInRing
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kod \(code ?? "yok"), \(remaining) saniye kaldı")
    }
}
