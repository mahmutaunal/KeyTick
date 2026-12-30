//
//  DemoMode.swift
//  KeyTick
//
//  Debug builds only: `KeyTick --demo [--tab export] [--popover] [--many]` runs with sample accounts held
//  in memory and never touches the real Keychain vault or Application Support.
//  AlpWare Studio — © 2026
//

#if DEBUG
import AppKit
import KeyTickCore
import SwiftUI

enum DemoMode {
    static let isEnabled = CommandLine.arguments.contains("--demo")

    @MainActor static let defaults = UserDefaults(suiteName: "com.alpwarestudio.KeyTick.demo") ?? .standard

    static var initialTab: SettingsTab? {
        guard isEnabled, let index = CommandLine.arguments.firstIndex(of: "--tab"),
              CommandLine.arguments.indices.contains(index + 1) else { return nil }
        return SettingsTab(rawValue: CommandLine.arguments[index + 1])
    }

    @MainActor
    static func makeStore() -> AuthenticatorStore {
        let store = AuthenticatorStore(
            secretStore: InMemorySecretStore(),
            metadataStore: InMemoryAccountMetadataStore(),
            userDefaults: defaults
        )
        guard !CommandLine.arguments.contains("--empty") else { return store }

        do {
            let work = try store.addGroup(name: "Work", colorIndex: 0)
            let finance = try store.addGroup(name: "Finance", colorIndex: 1)
            _ = try store.addGroup(name: "Personal", colorIndex: 4)
            let samples: [(String, String, String?, UUID?)] = [
                ("GitHub", "demo@example.com", "Company GitHub", work.id),
                ("AWS", "root@example.com", nil, work.id),
                ("Slack", "demo@example.com", nil, work.id),
                ("Binance", "demo@example.com", nil, finance.id),
                ("PayPal", "demo@example.com", nil, finance.id),
                ("Google", "demo@example.com", nil, nil),
                ("Discord", "demo", nil, nil)
            ]
            for (index, sample) in samples.enumerated() {
                try store.addAccount(
                    issuer: sample.0,
                    accountName: sample.1,
                    secretBase32: Base32.encode(Data("demo-secret-\(index)".utf8)),
                    customTitle: sample.2,
                    groupID: sample.3
                )
            }
            // `--many`: enough rows to judge scrolling and hover performance.
            if CommandLine.arguments.contains("--many") {
                for index in 0..<20 {
                    try store.addAccount(
                        issuer: "Service \(index + 1)",
                        accountName: "demo\(index)@example.com",
                        secretBase32: Base32.encode(Data("demo-many-\(index)".utf8)),
                        groupID: index.isMultiple(of: 3) ? work.id : nil
                    )
                }
            }
            if let google = store.accounts.first(where: { $0.issuer == "Google" }) { store.togglePin(google) }
        } catch {
            store.lastErrorMessage = error.localizedDescription
        }
        return store
    }
}

struct DemoWindowOpener: ViewModifier {
    let store: AuthenticatorStore
    let navigation: AppNavigationState
    let lock: AppLock
    @State private var popoverWindow: NSWindow?
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.task {
            if let tab = DemoMode.initialTab {
                navigation.openWindow = openWindow
                navigation.showSettings(tab: tab)
            }
            // `--panel`: what the global shortcut opens.
            if DemoMode.isEnabled, CommandLine.arguments.contains("--panel") {
                try? await Task.sleep(for: .seconds(1))
                QuickPanel.shared.toggle()
            }
            // `--popover`: the menu bar content in a normal window, for profiling.
            if DemoMode.isEnabled, CommandLine.arguments.contains("--popover") {
                let window = NSWindow(
                    contentViewController: NSHostingController(
                        rootView: MenuBarContentView(store: store, navigation: navigation, lock: lock)
                    )
                )
                window.title = "KeyTick Demo"
                window.isReleasedWhenClosed = false
                window.level = .floating
                window.orderFrontRegardless()
                popoverWindow = window
            }
        }
    }
}
#endif
