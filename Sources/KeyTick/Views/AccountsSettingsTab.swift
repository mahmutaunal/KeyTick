//
//  AccountsSettingsTab.swift
//  KeyTick
//
//  Liquid Glass account management screen with floating search capsule
//  and luminous glass account cards.
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct AccountsSettingsTab: View {
    @ObservedObject var store: AuthenticatorStore
    @ObservedObject var navigation: AppNavigationState

    @State private var searchText: String = ""
    @State private var showAddSheet: Bool = false
    @State private var editingAccount: OTPAccount?
    @State private var accountPendingDeletion: OTPAccount?
    @State private var toastMessage: String?

    @Environment(\.colorScheme) private var colorScheme

    private static let palette: [Color] = [
        Color(red: 0.22, green: 0.62, blue: 1.00),
        Color(red: 0.14, green: 0.78, blue: 0.60),
        Color(red: 0.62, green: 0.42, blue: 1.00),
        Color(red: 1.00, green: 0.56, blue: 0.20),
        Color(red: 0.96, green: 0.34, blue: 0.54),
        Color(red: 0.16, green: 0.76, blue: 0.88),
        Color(red: 0.50, green: 0.74, blue: 0.22),
        Color(red: 0.48, green: 0.56, blue: 0.76)
    ]

    private var filtered: [OTPAccount] {
        store.filteredAccounts(query: searchText)
    }

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hesaplar")
                        .font(.title2.weight(.bold))
                    Text("\(store.accounts.count) kayıtlı hesap · Tüm gizli anahtarlar macOS Keychain'de saklanır.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                LiquidGlassContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            navigation.selectedSettingsTab = .import
                        } label: {
                            Label("İçe Aktar", systemImage: "square.and.arrow.down")
                        }
                        .liquidGlassButton(prominent: false)

                        Button {
                            showAddSheet = true
                        } label: {
                            Label("Yeni Hesap", systemImage: "plus")
                        }
                        .liquidGlassButton(prominent: true)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)

            // Glass search capsule
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                TextField("Hesaplarda ara…", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8.5)
            .liquidGlass(in: Capsule(), variant: .regular, interactive: true, rimHighlight: 0.22)
            .padding(.horizontal, 20)

            // Content
            if store.accounts.isEmpty {
                emptyState
            } else if filtered.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text("“\(searchText)” ile eşleşen hesap bulunamadı.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LiquidGlassContainer(spacing: 8) {
                        LazyVStack(spacing: 8) {
                            ForEach(filtered) { account in
                                accountCard(account)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 4)
                        .padding(.bottom, 16)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let toastMessage {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(toastMessage)
                        .font(.callout.weight(.semibold))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .liquidGlass(
                    in: Capsule(),
                    variant: .regular,
                    tint: Color.green.opacity(0.18),
                    rimHighlight: 0.35
                )
                .padding(.bottom, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            if navigation.openAddAccountOnAppear {
                navigation.openAddAccountOnAppear = false
                showAddSheet = true
            }
        }
        .onChange(of: navigation.openAddAccountOnAppear) { _, shouldOpen in
            if shouldOpen {
                navigation.openAddAccountOnAppear = false
                showAddSheet = true
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AccountEditorSheet(mode: .add) { issuer, accountName, secret, algorithm, digits, period in
                try store.addAccount(
                    issuer: issuer,
                    accountName: accountName,
                    secretBase32: secret,
                    algorithm: algorithm,
                    digits: digits,
                    period: period
                )
                showToast("\(issuer.isEmpty ? accountName : issuer) eklendi")
            }
        }
        .sheet(item: $editingAccount) { account in
            AccountEditorSheet(mode: .edit(account)) { issuer, accountName, secret, algorithm, digits, period in
                var updated = account
                updated.issuer = issuer
                updated.accountName = accountName
                updated.algorithm = algorithm
                updated.digits = digits
                updated.period = period
                try store.updateAccount(updated, newSecretBase32: secret.isEmpty ? nil : secret)
                showToast("Değişiklikler kaydedildi")
            }
        }
        .confirmationDialog(
            "Hesabı Sil",
            isPresented: Binding(
                get: { accountPendingDeletion != nil },
                set: { if !$0 { accountPendingDeletion = nil } }
            ),
            presenting: accountPendingDeletion
        ) { account in
            Button("Sil", role: .destructive) {
                store.deleteAccount(account)
                showToast("\(account.displayTitle) silindi")
                accountPendingDeletion = nil
            }
            Button("Vazgeç", role: .cancel) {
                accountPendingDeletion = nil
            }
        } message: { account in
            Text("“\(account.displayTitle)” hesabı ve macOS Keychain'deki gizli anahtarı kalıcı olarak silinecek.")
        }
    }

    private func accountCard(_ account: OTPAccount) -> some View {
        let color = Self.palette[account.accentBucket % Self.palette.count]
        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [color.opacity(colorScheme == .dark ? 0.34 : 0.24), color.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 36, height: 36)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.22 : 0.55), lineWidth: 0.75)
                )
                .overlay(
                    Text(account.monogram)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(color)
                )

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text(account.displayTitle)
                        .font(.system(size: 13.5, weight: .semibold))
                    if account.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(color)
                    }
                    if !store.hasSecret(for: account) {
                        Text("Anahtar Eksik")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.red.opacity(0.14)))
                    }
                }

                HStack(spacing: 8) {
                    if let subtitle = account.displaySubtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("\(account.algorithm.displayName) · \(account.digits) hane · \(account.period)sn")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            HStack(spacing: 4) {
                Button {
                    if store.copyCode(for: account) != nil {
                        showToast("\(account.displayTitle) kodu kopyalandı")
                    }
                } label: {
                    Image(systemName: "doc.on.doc")
                        .frame(width: 26, height: 24)
                }
                .buttonStyle(.plain)
                .help("Kodu kopyala")

                Button {
                    store.togglePin(account)
                } label: {
                    Image(systemName: account.isPinned ? "pin.slash" : "pin")
                        .frame(width: 26, height: 24)
                }
                .buttonStyle(.plain)
                .help(account.isPinned ? "Sabitlemeyi kaldır" : "Üste sabitle")

                Button {
                    editingAccount = account
                } label: {
                    Image(systemName: "pencil")
                        .frame(width: 26, height: 24)
                }
                .buttonStyle(.plain)
                .help("Düzenle")

                Button(role: .destructive) {
                    accountPendingDeletion = account
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.red)
                        .frame(width: 26, height: 24)
                }
                .buttonStyle(.plain)
                .help("Sil")
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .liquidGlass(in: Capsule(), variant: .clear, interactive: true, rimHighlight: 0.16)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 14, style: .continuous),
            variant: .clear,
            rimHighlight: 0.20
        )
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "key.viewfinder")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 68, height: 68)
                .liquidGlass(
                    in: Circle(),
                    variant: .regular,
                    tint: Color.accentColor.opacity(0.14),
                    rimHighlight: 0.35
                )

            VStack(spacing: 4) {
                Text("Henüz hesap eklenmedi")
                    .font(.headline)
                Text("Manuel olarak yeni bir hesap ekleyin veya QR kod / metin dosyası ile toplu içe aktarın.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }

            LiquidGlassContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button("Toplu İçe Aktar") {
                        navigation.selectedSettingsTab = .import
                    }
                    .liquidGlassButton(prominent: true)

                    Button("Manuel Ekle") {
                        showAddSheet = true
                    }
                    .liquidGlassButton(prominent: false)
                }
            }
        }
        .padding(36)
        .frame(maxWidth: .infinity)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 20, style: .continuous),
            variant: .clear,
            rimHighlight: 0.22
        )
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func showToast(_ message: String) {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
            toastMessage = message
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            if toastMessage == message {
                withAnimation(.easeOut(duration: 0.2)) {
                    toastMessage = nil
                }
            }
        }
    }
}
