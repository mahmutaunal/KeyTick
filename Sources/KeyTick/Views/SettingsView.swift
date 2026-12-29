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
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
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
                .liquidGlass(in: Capsule(), variant: .clear, rimHighlight: 0.20)
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }
        } detail: {
            ZStack {
                AmbientGlassBackdrop(intensity: colorScheme == .dark ? 0.16 : 0.10)
                    .ignoresSafeArea()

                Group {
                    switch navigation.selectedSettingsTab {
                    case .accounts:
                        AccountsSettingsTab(store: store, navigation: navigation)
                    case .import:
                        ImportSettingsTab(store: store, navigation: navigation)
                    case .export:
                        ExportSettingsTab(store: store, navigation: navigation)
                    case .general:
                        GeneralSettingsTab(store: store, navigation: navigation)
                    case .about:
                        AboutSettingsTab()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
