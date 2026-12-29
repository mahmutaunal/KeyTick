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
                    Text("Dışa Aktar")
                        .font(.title2.weight(.bold))
                    Text("Hesaplarınızı telefona taşıyın veya yedekleyin. Her işlemden önce Touch ID ya da Mac parolanız istenir.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 18)

                scopeRow

                optionCard(
                    icon: "qrcode",
                    color: AccentPalette.color(0),
                    title: "Telefona Aktar",
                    text: "QR kodları ekranda gösterir. Google Authenticator hepsini birkaç taramada alır; diğer uygulamalar için tek tek kod da var.",
                    button: "QR Göster",
                    prominent: true
                ) {
                    qrExport = QRExport(items: store.exportItems(ids: selectedIDs))
                }

                optionCard(
                    icon: "lock.doc.fill",
                    color: AccentPalette.color(1),
                    title: "Parolalı Yedek (.keytick)",
                    text: "Parolanızla şifrelenir. Başlıklar, gruplar ve sıralama da korunur. Yedek almak için önerilen yol.",
                    button: "Yedekle…"
                ) {
                    showPasswordSheet = true
                }

                optionCard(
                    icon: "doc.plaintext.fill",
                    color: AccentPalette.color(3),
                    title: "Düz Metin (.txt)",
                    text: "Ente Auth ve otpauth:// okuyabilen uygulamalar için. Dosya şifresizdir.",
                    button: "Dışa Aktar…"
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
        .sheet(item: $qrExport) { ExportQRSheet(items: $0.items) }
        .sheet(isPresented: $showPasswordSheet) {
            BackupPasswordSheet(mode: .create) { password in
                let items = store.exportItems(ids: selectedIDs)
                let data = try EncryptedBackup.encrypt(items, password: password)
                // Let the sheet close before the save panel opens.
                Task {
                    save(
                        data,
                        name: "KeyTick Yedeği.\(EncryptedBackup.fileExtension)",
                        type: UTType(filenameExtension: EncryptedBackup.fileExtension) ?? .data,
                        count: items.count
                    )
                }
            }
        }
        .alert("Dosya şifresiz olacak", isPresented: $showPlainTextWarning) {
            Button("Vazgeç", role: .cancel) {}
            Button("Yine de Dışa Aktar") {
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
            Text("Dosyayı açan herkes 2FA kodlarınızı üretebilir. İşiniz bitince dosyayı silin.")
        }
    }

    private var scopeRow: some View {
        HStack {
            Text("Aktarılacak hesaplar")
                .font(.callout.weight(.medium))
            Spacer()
            Picker("Aktarılacak hesaplar", selection: $scope) {
                Text("Tümü (\(store.accounts.count))").tag(Scope.all)
                if !navigation.exportSelection.isEmpty {
                    Text("Seçilenler (\(navigation.exportSelection.count))").tag(Scope.selection)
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
        .liquidGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous), variant: .clear, rimHighlight: 0.2)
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
                    if await ExportAuthorizer.shared.authorize() { action() }
                }
            }
            .liquidGlassButton(prominent: prominent)
            .disabled(selectedIDs.isEmpty)
        }
        .padding(14)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), variant: .clear, rimHighlight: 0.22)
    }

    private func save(_ data: Data, name: String, type: UTType, count: Int) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            feedback = ("\(count) hesap “\(url.lastPathComponent)” dosyasına kaydedildi.", false)
        } catch {
            feedback = ("Kaydedilemedi: \(error.localizedDescription)", true)
        }
    }
}
