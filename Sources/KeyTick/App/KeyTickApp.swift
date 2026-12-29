//
//  KeyTickApp.swift
//  KeyTick
//
//  Ultra-lightweight macOS Menu Bar 2FA / TOTP Authenticator.
//  AlpWare Studio — © 2026
//

import AppKit
import KeyTickCore
import SwiftUI

public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case accounts
    case `import`
    case general
    case about

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .accounts: return "Hesaplar"
        case .import: return "İçe Aktar"
        case .general: return "Genel"
        case .about: return "Hakkında"
        }
    }

    public var iconName: String {
        switch self {
        case .accounts: return "person.2.badge.key"
        case .import: return "qrcode.viewfinder"
        case .general: return "gearshape"
        case .about: return "info.circle"
        }
    }
}

@MainActor
final class AppNavigationState: ObservableObject {
    @Published var selectedSettingsTab: SettingsTab = .accounts
    @Published var openAddAccountOnAppear: Bool = false

    func showSettings(tab: SettingsTab, openAddSheet: Bool = false, openWindow: OpenWindowAction) {
        selectedSettingsTab = tab
        openAddAccountOnAppear = openAddSheet
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: KeyTickSceneID.settings)

        // Ensure window comes forward even when already open behind another app.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            if let settingsWindow = NSApp.windows.first(where: { $0.title.contains("KeyTick Ayarları") }) {
                settingsWindow.makeKeyAndOrderFront(nil)
            }
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

enum KeyTickSceneID {
    static let settings = "keytick-settings-window"
}

@main
struct KeyTickApp: App {
    @StateObject private var store = AuthenticatorStore()
    @StateObject private var navigation = AppNavigationState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(store: store, navigation: navigation)
        } label: {
            Image(systemName: "key.viewfinder")
                .accessibilityLabel("KeyTick 2FA")
        }
        .menuBarExtraStyle(.window)

        Window("KeyTick Ayarları", id: KeyTickSceneID.settings) {
            SettingsView(store: store, navigation: navigation)
                .frame(minWidth: 680, idealWidth: 740, minHeight: 490, idealHeight: 540)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 740, height: 540)
        .windowStyle(.titleBar)
    }
}
