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
        case .accounts: return String(localized: "Accounts")
        case .import: return String(localized: "Import")
        case .export: return String(localized: "Export")
        case .general: return String(localized: "General")
        case .about: return String(localized: "About")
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
    @Published var scanScreenOnAppear: Bool = false
    @Published var accountToEdit: UUID?
    /// Accounts picked in the accounts tab for the export tab.
    @Published var exportSelection: Set<UUID> = []
    /// Only views inside a scene get a working action, and the quick panel is not in one.
    var openWindow: OpenWindowAction?

    func showSettings(
        tab: SettingsTab,
        openAddSheet: Bool = false,
        openCamera: Bool = false,
        scanScreen: Bool = false
    ) {
        openCameraOnAppear = openCamera
        scanScreenOnAppear = scanScreen
        selectedSettingsTab = tab
        openAddAccountOnAppear = openAddSheet
        NSApp.activate(ignoringOtherApps: true)
        openWindow?(id: KeyTickSceneID.settings)

        // Ensure window comes forward even when already open behind another app.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            if let settingsWindow = NSApp.windows.first(where: { $0.identifier?.rawValue.contains(KeyTickSceneID.settings) ?? false }) {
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
    @StateObject private var store: AuthenticatorStore
    @StateObject private var navigation = AppNavigationState()
    @StateObject private var lock: AppLock

    init() {
        let store = Self.makeStore()
        _store = StateObject(wrappedValue: store)
        _lock = StateObject(wrappedValue: AppLock(
            store: store,
            userDefaults: Self.defaults,
            authenticate: DeviceAuthenticator.authenticate
        ))
    }

    private static var defaults: UserDefaults {
        #if DEBUG
        if DemoMode.isEnabled { return DemoMode.defaults }
        #endif
        return .standard
    }

    @MainActor
    private static func makeStore() -> AuthenticatorStore {
        #if DEBUG
        if DemoMode.isEnabled { return DemoMode.makeStore() }
        #endif
        return AuthenticatorStore()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(store: store, navigation: navigation, lock: lock)
        } label: {
            Image(nsImage: MenuBarIcon.badge)
                .accessibilityLabel("KeyTick 2FA")
                .modifier(AppServices(store: store, navigation: navigation, lock: lock))
                #if DEBUG
                .modifier(DemoWindowOpener(store: store, navigation: navigation, lock: lock))
                #endif
        }
        .menuBarExtraStyle(.window)

        Window("KeyTick Settings", id: KeyTickSceneID.settings) {
            SettingsView(store: store, navigation: navigation, lock: lock)
                .frame(minWidth: 720, idealWidth: 800, minHeight: 520, idealHeight: 620)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 800, height: 620)
        .windowStyle(.titleBar)
    }
}

/// Lives on the menu bar label, the only view that exists for the app's whole lifetime.
private struct AppServices: ViewModifier {
    let store: AuthenticatorStore
    let navigation: AppNavigationState
    let lock: AppLock
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content
            .onAppear {
                navigation.openWindow = openWindow
                QuickPanel.shared.makeContent = {
                    AnyView(
                        MenuBarContentView(store: store, navigation: navigation, lock: lock, isQuickPanel: true)
                            .background(PanelMaterial())
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    )
                }
            }
            .task {
                HotKeyCenter.shared.start()
                while !Task.isCancelled {
                    await UpdateChecker.shared.checkIfDue()
                    try? await Task.sleep(for: .seconds(6 * 3600))
                }
            }
            .onReceive(DistributedNotificationCenter.default().publisher(for: Notification.Name("com.apple.screenIsLocked"))) { _ in
                lockEverything()
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in
                lockEverything()
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidResignActiveNotification)) { _ in
                lockEverything()
            }
    }

    private func lockEverything() {
        DeviceAuthenticator.forgetSecretAccess()
        lock.lockNow()
    }
}
