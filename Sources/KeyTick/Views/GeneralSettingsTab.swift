//
//  GeneralSettingsTab.swift
//  KeyTick
//
//  Liquid Glass general settings: launch-at-login, clipboard security,
//  display options, and vault reset.
//  AlpWare Studio — © 2026
//

import AppKit
import KeyTickCore
import ServiceManagement
import SwiftUI

struct GeneralSettingsTab: View {
    @ObservedObject var store: AuthenticatorStore
    @ObservedObject var navigation: AppNavigationState
    @ObservedObject var lock: AppLock
    @ObservedObject private var updates = UpdateChecker.shared

    @State private var launchAtLogin: Bool = (SMAppService.mainApp.status == .enabled)
    @State private var loginItemMessage: String?
    @State private var showDeleteAllConfirmation: Bool = false
    @State private var feedbackMessage: String?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("General")
                        .font(.title2.weight(.bold))
                    Text("Startup, security, appearance and backup preferences.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 18)

                glassSection(title: String(localized: "Startup"), icon: "power") {
                    Toggle("Launch KeyTick at login", isOn: $launchAtLogin)
                        .onChange(of: launchAtLogin) { _, newValue in
                            updateLaunchAtLogin(enabled: newValue)
                        }
                    if let loginItemMessage {
                        Text(loginItemMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                glassSection(title: String(localized: "Shortcut"), icon: "keyboard") {
                    HotKeyRecorder()
                }

                glassSection(title: String(localized: "Lock"), icon: "touchid") {
                    Toggle("Require Touch ID or password to show codes", isOn: Binding(
                        get: { lock.isEnabled },
                        set: { enabled in Task { await lock.setEnabled(enabled) } }
                    ))
                    if lock.isEnabled {
                        Divider().opacity(0.35)
                        HStack {
                            Text("Lock after closing")
                            Spacer()
                            Picker("Lock after closing", selection: $lock.delay) {
                                ForEach(AutoLockDelay.allCases) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }

                glassSection(title: String(localized: "Clipboard"), icon: "doc.on.clipboard") {
                    Toggle("Clear copied codes from the clipboard after 30 seconds", isOn: $store.autoClearClipboard)
                }

                glassSection(title: String(localized: "Appearance"), icon: "sparkles") {
                    Toggle("Show account / email under the title", isOn: $store.showAccountSubtitle)
                }

                glassSection(title: String(localized: "Backup"), icon: "square.and.arrow.up") {
                    HStack {
                        Text("Create an encrypted backup or move accounts to your phone.")
                            .font(.callout)
                        Spacer()
                        Button("Export…") {
                            navigation.selectedSettingsTab = .export
                        }
                        .liquidGlassButton()
                    }
                }

                glassSection(title: String(localized: "Updates"), icon: "arrow.triangle.2.circlepath") {
                    Toggle("Check for updates once a day", isOn: $updates.checksAutomatically)
                    Text("Asks GitHub for the latest version number. No account data is sent.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Divider().opacity(0.35)
                    HStack {
                        Text(updateStatus)
                            .font(.callout)
                        Spacer()
                        if let update = updates.available {
                            Button("Open Download Page") { NSWorkspace.shared.open(update.pageURL) }
                                .liquidGlassButton(prominent: true)
                        } else {
                            Button("Check Now") { Task { await updates.check() } }
                                .liquidGlassButton()
                                .disabled(updates.state == .checking)
                        }
                    }
                }

                glassSection(title: String(localized: "Danger Zone"), icon: "exclamationmark.triangle", tint: Color.red.opacity(0.08)) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Delete All Accounts")
                                .font(.callout.weight(.medium))
                            Text("Permanently removes every secret key and account record.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Delete All", role: .destructive) {
                            showDeleteAllConfirmation = true
                        }
                        .liquidGlassButton(tint: .red)
                        .disabled(store.accounts.isEmpty)
                    }
                }

                if let feedbackMessage {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(feedbackMessage)
                            .font(.callout.weight(.medium))
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .liquidGlass(
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous),
                        tint: Color.green.opacity(0.14)
                    )
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
        }
        .confirmationDialog(
            "Delete all accounts?",
            isPresented: $showDeleteAllConfirmation.hidden(by: lock)
        ) {
            Button("Permanently Delete All", role: .destructive) {
                store.deleteAllAccounts()
                feedbackMessage = String(localized: "All accounts and Keychain records were deleted.")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone. Make sure you have exported a backup first.")
        }
    }

    private var updateStatus: String {
        if let update = updates.available {
            return String(localized: "KeyTick \(update.version) is available.")
        }
        switch updates.state {
        case .idle: return String(localized: "Installed version: \(AppBranding.version)")
        case .checking: return String(localized: "Checking…")
        case .upToDate: return String(localized: "KeyTick is up to date.")
        case .noRelease: return String(localized: "No release has been published yet.")
        case .failed: return String(localized: "Could not check for updates. Try again later.")
        }
    }

    private func glassSection<Content: View>(
        title: String,
        icon: String,
        tint: Color? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .liquidGlass(
                in: RoundedRectangle(cornerRadius: 15, style: .continuous),
                tint: tint
            )
        }
    }

    private func updateLaunchAtLogin(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
                loginItemMessage = String(localized: "KeyTick will launch at login.")
            } else {
                try SMAppService.mainApp.unregister()
                loginItemMessage = String(localized: "KeyTick will no longer launch at login.")
            }
        } catch {
            loginItemMessage = String(localized: "Move the app to /Applications and try again (\(error.localizedDescription)).")
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }
}
