//
//  ExportSettingsTab.swift
//  KeyTick
//
//  One place for every way out: QR codes for a phone, an encrypted backup, or
//  plain otpauth text for other apps.
//  AlpWare Studio — © 2026
//

import AppKit
import KeyTickCore
import SwiftUI
import UniformTypeIdentifiers

struct ExportSettingsTab: View {
    private enum Scope: Hashable {
        case all
        case selection
        case group(UUID)
    }

    private struct QRExport: Identifiable {
        let id = UUID()
        let items: [ExportItem]
    }

    @ObservedObject var store: AuthenticatorStore
    @ObservedObject var navigation: AppNavigationState
    @EnvironmentObject private var lock: AppLock

    @State private var scope: Scope = .all
    @State private var qrExport: QRExport?
    @State private var showPasswordSheet = false
    @State private var showPlainTextWarning = false
    @State private var feedback: (text: String, isError: Bool)?

    private var selectedIDs: Set<UUID> {
        switch scope {
        case .all: return Set(store.accounts.map(\.id))
        case .selection: return navigation.exportSelection
        case .group(let id): return Set(store.accounts.filter { $0.groupID == id }.map(\.id))
        }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Export")
                        .font(.title2.weight(.bold))
                    Text("Move your accounts to a phone or back them up. Touch ID or your Mac password is required first.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 18)

                scopeRow

                optionCard(
                    icon: "qrcode",
                    color: AccentPalette.color(0),
                    title: String(localized: "Move to Phone"),
                    text: String(localized: "Shows QR codes on screen. Google Authenticator takes them all in a few scans; single codes work with any other app."),
                    button: String(localized: "Show QR"),
                    prominent: true
                ) {
                    qrExport = QRExport(items: store.exportItems(ids: selectedIDs))
                }

                optionCard(
                    icon: "lock.doc.fill",
                    color: AccentPalette.color(1),
                    title: String(localized: "Encrypted Backup (.keytick)"),
                    text: String(localized: "Encrypted with your password. Keeps titles, groups and order. The recommended way to back up."),
                    button: String(localized: "Back Up…")
                ) {
                    showPasswordSheet = true
                }

                optionCard(
                    icon: "doc.plaintext.fill",
                    color: AccentPalette.color(3),
                    title: String(localized: "Plain Text (.txt)"),
                    text: String(localized: "For Ente Auth and apps that read otpauth:// links. The file is not encrypted."),
                    button: String(localized: "Export…")
                ) {
                    showPlainTextWarning = true
                }

                if let feedback {
                    Label(feedback.text, systemImage: feedback.isError ? "xmark.octagon.fill" : "checkmark.circle.fill")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(feedback.isError ? Color.red : Color.green)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .onAppear {
            if !navigation.exportSelection.isEmpty { scope = .selection }
        }
        .onDisappear { navigation.exportSelection = [] }
        .sheet(item: $qrExport.hidden(by: lock)) { ExportQRSheet(items: $0.items) }
        .sheet(isPresented: $showPasswordSheet.hidden(by: lock)) {
            BackupPasswordSheet(mode: .create) { password in
                let items = store.exportItems(ids: selectedIDs)
                let data = try EncryptedBackup.encrypt(items, password: password)
                // Let the sheet close before the save panel opens.
                Task {
                    save(
                        data,
                        name: String(localized: "KeyTick Backup.\(EncryptedBackup.fileExtension)"),
                        type: UTType(filenameExtension: EncryptedBackup.fileExtension) ?? .data,
                        count: items.count
                    )
                }
            }
        }
        .alert("The file will not be encrypted", isPresented: $showPlainTextWarning.hidden(by: lock)) {
            Button("Cancel", role: .cancel) {}
            Button("Export Anyway") {
                Task {
                    save(
                        Data(store.exportAsOTPAuthText(ids: selectedIDs).utf8),
                        name: "keytick-export.txt",
                        type: .plainText,
                        count: selectedIDs.count
                    )
                }
            }
        } message: {
            Text("Anyone who opens the file can generate your 2FA codes. Delete it when you are done.")
        }
    }

    private var scopeRow: some View {
        HStack {
            Text("Accounts to export")
                .font(.callout.weight(.medium))
            Spacer()
            Picker("Accounts to export", selection: $scope) {
                Text("All (\(store.accounts.count))").tag(Scope.all)
                if !navigation.exportSelection.isEmpty {
                    Text("Selected (\(navigation.exportSelection.count))").tag(Scope.selection)
                }
                ForEach(store.groups) { group in
                    Text("\(group.name) (\(store.accounts.filter { $0.groupID == group.id }.count))")
                        .tag(Scope.group(group.id))
                }
            }
            .labelsHidden()
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func optionCard(
        icon: String,
        color: Color,
        title: String,
        text: String,
        button: String,
        prominent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 42, height: 42)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.opacity(0.16)))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.callout.weight(.semibold))
                Text(text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button(button) {
                feedback = nil
                Task {
                    if await DeviceAuthenticator.authorizeSecretAccess() { action() }
                }
            }
            .liquidGlassButton(prominent: prominent)
            .disabled(selectedIDs.isEmpty)
        }
        .padding(14)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func save(_ data: Data, name: String, type: UTType, count: Int) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type]
        // The panel stays usable while the app locks behind it.
        guard panel.runModal() == .OK, !lock.isLocked, let url = panel.url else { return }
        do {
            try data.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            feedback = (String(localized: "\(accountCountText(count)) saved to “\(url.lastPathComponent)”."), false)
        } catch {
            feedback = (String(localized: "Could not save: \(error.localizedDescription)"), true)
        }
    }
}
