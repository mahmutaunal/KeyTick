//
//  MenuBarContentView.swift
//  KeyTick
//
//  Liquid Glass native macOS MenuBarExtra (.window) popover view.
//  Features floating capsule search, individual glass token cards inside
//  GlassEffectContainer, and a floating glass footer control dock.
//  AlpWare Studio — © 2026
//

import AppKit
import KeyTickCore
import SwiftUI

struct MenuBarContentView: View {
    @ObservedObject var store: AuthenticatorStore
    @ObservedObject var navigation: AppNavigationState

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchText: String = ""
    @State private var hoveredID: UUID?
    @State private var selectedIndex: Int = 0
    @State private var copiedAccountID: UUID?
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var hostWindow: NSWindow?

    @FocusState private var isSearchFocused: Bool

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var sections: [AccountSection] {
        store.sections(query: searchText)
    }

    private func isCollapsed(_ section: AccountSection) -> Bool {
        !isSearching && section.group?.isCollapsed == true
    }

    /// Accounts the keyboard can reach: everything except collapsed groups.
    private var filteredAccounts: [OTPAccount] {
        sections.filter { !isCollapsed($0) }.flatMap(\.accounts)
    }

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 0.25)) { context in
            let now = context.date
            VStack(spacing: 0) {
                searchHeader

                if let errorMessage = store.lastErrorMessage {
                    errorBanner(errorMessage)
                }

                if store.accounts.isEmpty {
                    emptyVaultView
                } else if sections.isEmpty {
                    noMatchesView
                } else {
                    accountList(now: now)
                }

                footerDock
            }
        }
        .frame(width: 358)
        .popoverGlassBackdrop()
        .background(
            WindowObserver(
                onAttach: { window in
                    hostWindow = window
                    window.isOpaque = false
                    window.backgroundColor = .clear
                },
                onDidBecomeKey: {
                    focusSearchField()
                },
                onDidResignKey: {
                    hoveredID = nil
                }
            )
        )
        .onAppear {
            focusSearchField()
        }
        .onChange(of: filteredAccounts.count, initial: false) { _, count in
            selectedIndex = max(0, min(count - 1, selectedIndex))
        }
        .onChange(of: searchText, initial: false) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.downArrow) {
            let count = filteredAccounts.count
            guard count > 0 else { return .ignored }
            selectedIndex = min(count - 1, selectedIndex + 1)
            return .handled
        }
        .onKeyPress(.upArrow) {
            let count = filteredAccounts.count
            guard count > 0 else { return .ignored }
            selectedIndex = max(0, selectedIndex - 1)
            return .handled
        }
        .onKeyPress(.return) {
            let items = filteredAccounts
            guard !items.isEmpty else { return .ignored }
            let clamped = max(0, min(items.count - 1, selectedIndex))
            handleCopyAndClose(account: items[clamped])
            return .handled
        }
        .onKeyPress(.escape) {
            if !searchText.isEmpty {
                searchText = ""
                return .handled
            }
            closePopover()
            return .handled
        }
    }

    // MARK: - Liquid Glass Search Capsule

    private var searchHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isSearchFocused ? Color.accentColor : Color.secondary)
                .animation(.easeOut(duration: 0.16), value: isSearchFocused)

            TextField("Servis veya hesap ara…", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium))
                .focused($isSearchFocused)
                .onSubmit {
                    let items = filteredAccounts
                    guard !items.isEmpty else { return }
                    let clamped = max(0, min(items.count - 1, selectedIndex))
                    handleCopyAndClose(account: items[clamped])
                }

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    focusSearchField()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Aramayı temizle")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .liquidGlass(
            in: Capsule(),
            variant: .regular,
            tint: isSearchFocused ? Color.accentColor.opacity(colorScheme == .dark ? 0.10 : 0.06) : nil,
            interactive: true,
            rimHighlight: isSearchFocused ? 0.45 : 0.18
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    isSearchFocused ? Color.accentColor.opacity(0.45) : Color.clear,
                    lineWidth: 1.0
                )
        )
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Floating Glass Accounts List

    private func accountList(now: Date) -> some View {
        let items = filteredAccounts
        let sections = self.sections
        // A lone "Hesaplar" section needs no heading.
        let showsHeaders = sections.count > 1 || sections.first?.kind != .ungrouped
        let selectedID = items.indices.contains(selectedIndex) ? items[selectedIndex].id : nil
        let estimatedHeight = CGFloat(items.count) * 60.0 + (showsHeaders ? CGFloat(sections.count) * 29.0 : 0) + 10.0
        let listHeight = min(max(estimatedHeight, 68), 440)

        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LiquidGlassContainer(spacing: 8) {
                    LazyVStack(spacing: 7) {
                        ForEach(sections) { section in
                            if showsHeaders {
                                sectionHeader(section)
                            }
                            ForEach(isCollapsed(section) ? [] : section.accounts) { account in
                            let code = store.code(for: account, at: now)
                            let remaining = TOTPGenerator.remainingSeconds(at: now, period: account.period)
                            let fraction = TOTPGenerator.remainingFraction(at: now, period: account.period)

                            TokenRowView(
                                store: store,
                                account: account,
                                code: code,
                                remainingSeconds: remaining,
                                remainingFraction: fraction,
                                showSubtitle: store.showAccountSubtitle,
                                showSecondsInRing: store.showSecondsInRing,
                                isHovered: hoveredID == account.id,
                                isKeyboardSelected: account.id == selectedID && isSearchFocused && copiedAccountID == nil,
                                isCopied: copiedAccountID == account.id,
                                onTap: {
                                    handleCopyAndClose(account: account)
                                },
                                onEdit: {
                                    closePopover()
                                    navigation.accountToEdit = account.id
                                    navigation.showSettings(tab: .accounts, openWindow: openWindow)
                                },
                                onDelete: {
                                    confirmDeletion(of: account)
                                }
                            )
                            .id(account.id)
                            .onHover { inside in
                                hoveredID = inside ? account.id : (hoveredID == account.id ? nil : hoveredID)
                            }
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                }
            }
            .frame(height: listHeight)
            .onChange(of: selectedIndex, initial: false) { _, newIndex in
                if newIndex >= 0 && newIndex < items.count {
                    withAnimation(.easeOut(duration: 0.14)) {
                        proxy.scrollTo(items[newIndex].id)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func sectionHeader(_ section: AccountSection) -> some View {
        let label = HStack(spacing: 6) {
            Image(systemName: section.iconName)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(section.accentColor)
            Text(section.title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text("\(section.accounts.count)")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
            Spacer()
            if section.group != nil, !isSearching {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isCollapsed(section) ? 0 : 90))
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 22)
        .contentShape(Rectangle())

        if let group = section.group, !isSearching {
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    store.toggleCollapsed(group)
                }
            } label: { label }
            .buttonStyle(.plain)
            .help(group.isCollapsed ? "Grubu aç" : "Grubu daralt")
        } else {
            label
        }
    }

    // MARK: - Empty / No Matches States

    private var emptyVaultView: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.24, green: 0.72, blue: 1.0).opacity(0.32),
                                Color(red: 0.44, green: 0.38, blue: 1.0).opacity(0.18)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 58, height: 58)
                    .blur(radius: 8)

                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 54, height: 54)
                    .liquidGlass(
                        in: Circle(),
                        variant: .regular,
                        tint: Color.accentColor.opacity(0.12),
                        rimHighlight: 0.35
                    )
            }

            VStack(spacing: 5) {
                Text("Henüz 2FA hesabı yok")
                    .font(.system(size: 14, weight: .semibold))
                Text("Google Authenticator'daki aktarım QR kodunu Mac'inizin kamerasına gösterin, hesaplarınız saniyeler içinde gelsin.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
            }

            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        closePopover()
                        navigation.showSettings(tab: .import, openCamera: true, openWindow: openWindow)
                    } label: {
                        Label("Kamerayla Tara", systemImage: "camera.viewfinder")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .liquidGlassButton(prominent: true)
                    .controlSize(.small)

                    Button {
                        closePopover()
                        navigation.showSettings(tab: .accounts, openAddSheet: true, openWindow: openWindow)
                    } label: {
                        Label("Ekle", systemImage: "plus")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .liquidGlassButton(prominent: false)
                    .controlSize(.small)
                }
            }
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 16, style: .continuous),
            variant: .clear,
            rimHighlight: 0.22
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var noMatchesView: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.secondary)
            Text("“\(searchText)” için sonuç bulunamadı")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 16, style: .continuous),
            variant: .clear,
            rimHighlight: 0.16
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.system(size: 12))
            Text(message)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(3)
            Spacer()
            Button(store.isVaultLoaded ? "Kapat" : "Tekrar Dene") {
                if store.isVaultLoaded {
                    store.lastErrorMessage = nil
                } else {
                    store.reload()
                }
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 12, style: .continuous),
            variant: .clear,
            tint: Color.orange.opacity(0.18),
            rimHighlight: 0.24
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    // MARK: - Floating Liquid Glass Footer Dock

    private var footerDock: some View {
        LiquidGlassContainer(spacing: 10) {
            HStack(spacing: 8) {
                // Status pill
                HStack(spacing: 6) {
                    Circle()
                        .fill(copiedAccountID != nil ? Color.green : Color(red: 0.24, green: 0.78, blue: 0.98))
                        .frame(width: 6, height: 6)
                        .shadow(
                            color: (copiedAccountID != nil ? Color.green : Color(red: 0.24, green: 0.78, blue: 0.98)).opacity(0.65),
                            radius: 3
                        )
                    Text(footerStatusText)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(copiedAccountID != nil ? Color.green : Color.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .liquidGlass(
                    in: Capsule(),
                    variant: .clear,
                    tint: copiedAccountID != nil ? Color.green.opacity(0.16) : nil,
                    rimHighlight: 0.18
                )

                Spacer()

                // Grouped action dock pill
                HStack(spacing: 2) {
                    Button {
                        closePopover()
                        navigation.showSettings(tab: .import, openCamera: true, openWindow: openWindow)
                    } label: {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.78))
                            .frame(width: 28, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Kamerayla QR tara")

                    Button {
                        closePopover()
                        navigation.showSettings(tab: .accounts, openWindow: openWindow)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.78))
                            .frame(width: 28, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(",", modifiers: .command)
                    .help("Ayarlar (⌘,)")

                    Menu {
                        Button("Ayarlar…") {
                            closePopover()
                            navigation.showSettings(tab: .accounts, openWindow: openWindow)
                        }
                        Button("Kamerayla QR Tara…") {
                            closePopover()
                            navigation.showSettings(tab: .import, openCamera: true, openWindow: openWindow)
                        }
                        Button("Dosyadan İçe Aktar…") {
                            closePopover()
                            navigation.showSettings(tab: .import, openWindow: openWindow)
                        }
                        Button("Dışa Aktar…") {
                            closePopover()
                            navigation.showSettings(tab: .export, openWindow: openWindow)
                        }
                        Button("Yeni Hesap Ekle…") {
                            closePopover()
                            navigation.showSettings(tab: .accounts, openAddSheet: true, openWindow: openWindow)
                        }
                        Divider()
                        Button("KeyTick Hakkında") {
                            closePopover()
                            navigation.showSettings(tab: .about, openWindow: openWindow)
                        }
                        Divider()
                        Button("KeyTick'ten Çık") {
                            NSApp.terminate(nil)
                        }
                        .keyboardShortcut("q", modifiers: .command)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.78))
                            .frame(width: 28, height: 24)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 28, height: 24)
                    .help("Daha fazla")
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .liquidGlass(
                    in: Capsule(),
                    variant: .regular,
                    interactive: true,
                    rimHighlight: 0.24
                )
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 7)
        .padding(.bottom, 12)
    }

    private var footerStatusText: String {
        if copiedAccountID != nil {
            return "Kopyalandı ✓"
        }
        if store.accounts.isEmpty {
            return "KeyTick · AlpWare Studio"
        }
        let count = sections.reduce(0) { $0 + $1.accounts.count }
        if !isSearching {
            return "\(count) hesap"
        }
        return "\(count) sonuç"
    }

    // MARK: - Actions

    private func focusSearchField() {
        selectedIndex = 0
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(35))
            isSearchFocused = true
        }
    }

    private func handleCopyAndClose(account: OTPAccount) {
        guard copiedAccountID == nil else { return }
        guard store.copyCode(for: account) != nil else { return }

        withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
            copiedAccountID = account.id
        }

        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(430))
            guard !Task.isCancelled else { return }
            closePopover()
            try? await Task.sleep(for: .milliseconds(160))
            copiedAccountID = nil
            searchText = ""
            selectedIndex = 0
        }
    }

    /// Deleting destroys the only copy of the secret, so it always asks first.
    private func confirmDeletion(of account: OTPAccount) {
        closePopover()
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "“\(account.displayTitle)” silinsin mi?"
        alert.informativeText = "Gizli anahtar Keychain'den kalıcı olarak silinir. Bu hesapta 2FA açıksa giriş yapamayabilirsiniz."
        alert.addButton(withTitle: "Vazgeç")
        alert.addButton(withTitle: "Sil").hasDestructiveAction = true
        if alert.runModal() == .alertSecondButtonReturn {
            store.deleteAccount(account)
        }
    }

    private func closePopover() {
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(25))
            if let hostWindow, hostWindow.isVisible {
                hostWindow.orderOut(nil)
            }
        }
    }
}
