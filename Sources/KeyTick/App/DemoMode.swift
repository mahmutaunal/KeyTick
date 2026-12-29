//
//  DemoMode.swift
//  KeyTick
//
//  Debug builds only: `KeyTick --demo [--tab export]` runs with sample accounts held
//  in memory and never touches the real Keychain vault or Application Support.
//  AlpWare Studio — © 2026
//

#if DEBUG
import KeyTickCore
import SwiftUI

enum DemoMode {
    static let isEnabled = CommandLine.arguments.contains("--demo")

    static var initialTab: SettingsTab? {
        guard isEnabled, let index = CommandLine.arguments.firstIndex(of: "--tab"),
              CommandLine.arguments.indices.contains(index + 1) else { return nil }
        return SettingsTab(rawValue: CommandLine.arguments[index + 1])
    }

    @MainActor
    static func makeStore() -> AuthenticatorStore {
        let suite = "com.alpwarestudio.KeyTick.demo"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        let store = AuthenticatorStore(
            secretStore: InMemorySecretStore(),
            metadataStore: InMemoryAccountMetadataStore(),
            userDefaults: defaults
        )
        guard !CommandLine.arguments.contains("--empty") else { return store }

        do {
            let work = try store.addGroup(name: "İş", colorIndex: 0)
            let finance = try store.addGroup(name: "Finans", colorIndex: 1)
            _ = try store.addGroup(name: "Kişisel", colorIndex: 4)
            let samples: [(String, String, String?, UUID?)] = [
                ("GitHub", "demo@example.com", "Şirket GitHub", work.id),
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
            if let google = store.accounts.first(where: { $0.issuer == "Google" }) { store.togglePin(google) }
        } catch {
            store.lastErrorMessage = error.localizedDescription
        }
        return store
    }
}

struct DemoWindowOpener: ViewModifier {
    let navigation: AppNavigationState
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.task {
            if let tab = DemoMode.initialTab {
                navigation.showSettings(tab: tab, openWindow: openWindow)
            }
        }
    }
}
#endif
