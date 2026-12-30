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
    case export
    case general
    case about

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .accounts: return "Hesaplar"
        case .import: return "İçe Aktar"
        case .export: return "Dışa Aktar"
        case .general: return "Genel"
        case .about: return "Hakkında"
        }
    }

    public var iconName: String {
        switch self {
        case .accounts: return "person.2.badge.key"
        case .import: return "camera.viewfinder"
        case .export: return "square.and.arrow.up"
        case .general: return "gearshape"
        case .about: return "info.circle"
        }
    }
}

@MainActor
final class AppNavigationState: ObservableObject {
    @Published var selectedSettingsTab: SettingsTab = .accounts
    @Published var openAddAccountOnAppear: Bool = false
    @Published var openCameraOnAppear: Bool = false
    @Published var accountToEdit: UUID?
    /// Accounts picked in the accounts tab for the export tab.
    @Published var exportSelection: Set<UUID> = []

    func showSettings(
        tab: SettingsTab,
        openAddSheet: Bool = false,
        openCamera: Bool = false,
        openWindow: OpenWindowAction
    ) {
        openCameraOnAppear = openCamera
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
    @StateObject private var store = KeyTickApp.makeStore()
    @StateObject private var navigation = AppNavigationState()

    @MainActor
    private static func makeStore() -> AuthenticatorStore {
        #if DEBUG
        if DemoMode.isEnabled { return DemoMode.makeStore() }
        #endif
        return AuthenticatorStore()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(store: store, navigation: navigation)
        } label: {
            MenuBarIcon(style: store.menuBarIconStyle)
                .accessibilityLabel("KeyTick 2FA")
                #if DEBUG
                .modifier(DemoWindowOpener(store: store, navigation: navigation))
                #endif
        }
        .menuBarExtraStyle(.window)

        Window("KeyTick Ayarları", id: KeyTickSceneID.settings) {
            SettingsView(store: store, navigation: navigation)
                .frame(minWidth: 720, idealWidth: 800, minHeight: 520, idealHeight: 620)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 800, height: 620)
        .windowStyle(.titleBar)
    }
}
