//
//  SettingsView.swift
//  KeyTick
//
//  Liquid Glass macOS Settings window with floating sidebar navigation
//  and subtle ambient optical depth backdrop.
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: AuthenticatorStore
    @ObservedObject var navigation: AppNavigationState
    @ObservedObject var lock: AppLock

    var body: some View {
        // Overlaid rather than replaced, so a half-finished import survives locking.
        splitView
            .disabled(lock.isLocked)
            .accessibilityHidden(lock.isLocked)
            .overlay {
                if lock.isLocked {
                    LockView(lock: lock) { Task { await lock.unlock() } }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(nsColor: .windowBackgroundColor))
                }
            }
            .environmentObject(lock)
            .background(
                WindowObserver(
                    onAttach: { _ in },
                    onDidBecomeKey: {},
                    onVisibilityChange: { lock.setWindow("settings", visible: $0) }
                )
            )
    }

    private var splitView: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: Binding(
                get: { navigation.selectedSettingsTab },
                set: { if let tab = $0 { navigation.selectedSettingsTab = tab } }
            )) { tab in
                Label {
                    Text(tab.title)
                        .font(.system(size: 13, weight: .medium))
                } icon: {
                    Image(systemName: tab.iconName)
                        .font(.system(size: 13, weight: .semibold))
                }
                .padding(.vertical, 2)
                .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 175, ideal: 192, max: 225)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 6) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.accentColor)
                    Text(AppBranding.studioName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("v\(AppBranding.version)")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .liquidGlass(in: Capsule())
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }
        } detail: {
            Group {
                switch navigation.selectedSettingsTab {
                case .accounts:
                    AccountsSettingsTab(store: store, navigation: navigation)
                case .import:
                    ImportSettingsTab(store: store, navigation: navigation)
                case .export:
                    ExportSettingsTab(store: store, navigation: navigation)
                case .general:
                    GeneralSettingsTab(store: store, navigation: navigation, lock: lock)
                case .about:
                    AboutSettingsTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
