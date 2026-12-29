//
//  GeneralSettingsTab.swift
//  KeyTick
//
//  Liquid Glass general settings: launch-at-login, clipboard security,
//  display options, export, and vault reset.
//  AlpWare Studio — © 2026
//

import AppKit
import KeyTickCore
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct GeneralSettingsTab: View {
    @ObservedObject var store: AuthenticatorStore

    @State private var launchAtLogin: Bool = (SMAppService.mainApp.status == .enabled)
    @State private var loginItemMessage: String?
    @State private var showExportWarning: Bool = false
    @State private var showDeleteAllConfirmation: Bool = false
    @State private var feedbackMessage: String?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Genel")
                        .font(.title2.weight(.bold))
                    Text("Başlangıç, pano güvenliği, görünüm ve yedekleme tercihleri.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 18)

                glassSection(title: "Başlangıç", icon: "power") {
                    Toggle("macOS açılışında KeyTick'i başlat", isOn: $launchAtLogin)
                        .onChange(of: launchAtLogin) { _, newValue in
                            updateLaunchAtLogin(enabled: newValue)
                        }
                    if let loginItemMessage {
                        Text(loginItemMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                glassSection(title: "Güvenlik & Pano", icon: "lock.shield") {
                    Toggle("Kopyalanan kodu 30 saniye sonra panodan temizle", isOn: $store.autoClearClipboard)
                    Divider().opacity(0.35)
                    Toggle("Kodu gizli (ConcealedType) olarak işaretle", isOn: $store.markClipboardConcealed)
                    Text("Gizli işaret, pano yöneticilerinin (Raycast, Maccy vb.) 2FA kodlarınızı geçmişe kaydetmesini önler.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                glassSection(title: "Görünüm", icon: "sparkles") {
                    Toggle("Satırlarda hesap / e-posta alt başlığını göster", isOn: $store.showAccountSubtitle)
                    Divider().opacity(0.35)
                    Toggle("Geri sayım halkası içinde saniye sayısını göster", isOn: $store.showSecondsInRing)
                }

                glassSection(title: "Yedekleme", icon: "square.and.arrow.up") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Düz Metin Yedeği (Ente Auth uyumlu)")
                                .font(.callout.weight(.medium))
                            Text("Tüm hesaplar standart otpauth://totp/ satırları olarak kaydedilir.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Dışa Aktar…") {
                            showExportWarning = true
                        }
                        .liquidGlassButton(prominent: false)
                        .disabled(store.accounts.isEmpty)
                    }
                }

                glassSection(title: "Tehlikeli Bölge", icon: "exclamationmark.triangle", tint: Color.red.opacity(0.08)) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tüm Hesapları Sil")
                                .font(.callout.weight(.medium))
                            Text("Keychain'deki tüm gizli anahtarları ve hesap kayıtlarını kalıcı olarak temizler.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Tümünü Sil", role: .destructive) {
                            showDeleteAllConfirmation = true
                        }
                        .liquidGlassButton(prominent: false, tint: .red)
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
                        variant: .clear,
                        tint: Color.green.opacity(0.14),
                        rimHighlight: 0.25
                    )
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
        }
        .alert("Güvenlik Uyarısı", isPresented: $showExportWarning) {
            Button("Vazgeç", role: .cancel) {}
            Button("Anladım, Dışa Aktar") {
                exportAccountsToFile()
            }
        } message: {
            Text("Dışa aktarılacak dosya gizli anahtarlarınızı şifresiz düz metin olarak içerecektir. Güvenli bir yerde saklayın ve işiniz bitince silin.")
        }
        .confirmationDialog(
            "Tüm hesaplar silinsin mi?",
            isPresented: $showDeleteAllConfirmation
        ) {
            Button("Tümünü Kalıcı Olarak Sil", role: .destructive) {
                store.deleteAllAccounts()
                feedbackMessage = "Tüm hesaplar ve Keychain kayıtları silindi."
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Bu işlem geri alınamaz. Önce yedeğinizi dışa aktardığınızdan emin olun.")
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
                variant: .clear,
                tint: tint,
                rimHighlight: 0.22
            )
        }
    }

    private func updateLaunchAtLogin(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
                loginItemMessage = "Açılışta otomatik başlatma etkinleştirildi."
            } else {
                try SMAppService.mainApp.unregister()
                loginItemMessage = "Açılışta otomatik başlatma kapatıldı."
            }
        } catch {
            loginItemMessage = "Not: Uygulamayı /Applications klasörüne taşıdıktan sonra tekrar deneyin (\(error.localizedDescription))."
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    private func exportAccountsToFile() {
        let panel = NSSavePanel()
        panel.title = "KeyTick Hesaplarını Dışa Aktar"
        panel.nameFieldStringValue = "keytick-backup.txt"
        panel.allowedContentTypes = [.plainText]

        guard panel.runModal() == .OK, let url = panel.url else { return }
        let content = store.exportAsOTPAuthText()
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            feedbackMessage = "Yedek \(url.lastPathComponent) konumuna kaydedildi."
        } catch {
            feedbackMessage = "Dışa aktarma hatası: \(error.localizedDescription)"
        }
    }
}
