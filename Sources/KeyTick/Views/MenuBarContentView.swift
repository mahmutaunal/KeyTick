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
    @ObservedObject var lock: AppLock
    /// True when shown by the global shortcut instead of the menu bar icon.
    var isQuickPanel = false
    @ObservedObject private var updates = UpdateChecker.shared

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchText: String = ""
    /// Not observed here on purpose: only `TokenCodeView` redraws on a tick.
    @State private var clock = PopoverClock()
    @State private var selectedIndex: Int = 0
    @State private var copiedAccountID: UUID?
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var hostWindow: NSWindow?
    @State private var didAskToUnlock = false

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

    /// Depends on the accounts alone, never on the search or on collapsed groups: macOS doesn't
    /// shrink an open `MenuBarExtra` window with its content, it leaves the content floating in
    /// the middle. Empty vaults have nothing to search and keep their natural height.
    private var panelHeight: CGFloat? {
        guard !store.accounts.isEmpty else { return nil }
        let all = store.sections(query: "")
        let headers = showsHeaders(all) ? CGFloat(all.count) * 29 : 0
        let list = CGFloat(store.accounts.count) * 60 + headers + 10
        let searchAndFooter: CGFloat = 103
        return max(240, searchAndFooter + min(list, 440))
    }

    /// A lone "Accounts" section needs no heading.
    private func showsHeaders(_ sections: [AccountSection]) -> Bool {
        sections.count > 1 || sections.first?.kind != .ungrouped
    }

    var body: some View {
        Group {
            if lock.isLocked {
                LockView(lock: lock, onUnlock: unlock)
                    .frame(maxHeight: .infinity)
            } else {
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
                        accountList
                    }

                    footerDock
                }
            }
        }
        .frame(width: 358, height: panelHeight)
        .popoverBackdrop()
        .background(
            WindowObserver(
                onAttach: { window in
                    hostWindow = window
                    if !isQuickPanel { QuickPanel.shared.menuWindow = window }
                    window.isOpaque = false
                    window.backgroundColor = .clear
                },
                onDidBecomeKey: {
                    focusSearchField()
                    // Ask right away; pressing a button first would be a wasted click.
                    // Once per opening, or a cancelled prompt would come straight back.
                    if lock.isLocked, !didAskToUnlock, !lock.isAuthenticating {
                        didAskToUnlock = true
                        unlock()
                    }
                },
                onVisibilityChange: { isVisible in
                    clock.setRunning(isVisible)
                    lock.setWindow(isQuickPanel ? "panel" : "popover", visible: isVisible)
                    if !isVisible, !lock.isAuthenticating { didAskToUnlock = false }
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
            guard !lock.isLocked, !items.isEmpty else { return .ignored }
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

            TextField("Search service or account…", text: $searchText)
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
                .help("Clear search")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .liquidGlass(
            in: Capsule(),
            tint: isSearchFocused ? Color.accentColor.opacity(colorScheme == .dark ? 0.10 : 0.06) : nil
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

    private var accountList: some View {
        let items = filteredAccounts
        let sections = self.sections
        let showsHeaders = showsHeaders(sections)
        let selectedID = items.indices.contains(selectedIndex) ? items[selectedIndex].id : nil

        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 7) {
                    ForEach(sections) { section in
                        if showsHeaders {
                            sectionHeader(section)
                        }
                        ForEach(isCollapsed(section) ? [] : section.accounts) { account in
                            TokenRowView(
                                store: store,
                                clock: clock,
                                account: account,
                                showSubtitle: store.showAccountSubtitle,
                                isKeyboardSelected: account.id == selectedID && isSearchFocused && copiedAccountID == nil,
                                isCopied: copiedAccountID == account.id,
                                onTap: {
                                    handleCopyAndClose(account: account)
                                },
                                onEdit: {
                                    closePopover()
                                    navigation.accountToEdit = account.id
                                    navigation.showSettings(tab: .accounts)
                                },
                                onDelete: {
                                    confirmDeletion(of: account)
                                }
                            )
                            .id(account.id)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
            }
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
            .help(group.isCollapsed ? String(localized: "Expand group") : String(localized: "Collapse group"))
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
                        tint: Color.accentColor.opacity(0.12)
                    )
            }

            VStack(spacing: 5) {
                Text("No 2FA accounts yet")
                    .font(.system(size: 14, weight: .semibold))
                Text("Show the Google Authenticator export QR code to your Mac's camera and your accounts arrive in seconds.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
            }

            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        closePopover()
                        navigation.showSettings(tab: .import, openCamera: true)
                    } label: {
                        Label("Scan with Camera", systemImage: "camera.viewfinder")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .liquidGlassButton(prominent: true)
                    .controlSize(.small)

                    Button {
                        closePopover()
                        navigation.showSettings(tab: .accounts, openAddSheet: true)
                    } label: {
                        Label("Add", systemImage: "plus")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .liquidGlassButton()
                    .controlSize(.small)
                }
            }
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var noMatchesView: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.secondary)
            Text("No results for “\(searchText)”")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
            Button(store.isVaultLoaded ? String(localized: "Dismiss") : String(localized: "Try Again")) {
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
            tint: Color.orange.opacity(0.18)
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
                    tint: copiedAccountID != nil ? Color.green.opacity(0.16) : nil
                )

                Spacer()

                // Grouped action dock pill
                HStack(spacing: 2) {
                    Button {
                        closePopover()
                        navigation.showSettings(tab: .import, openCamera: true)
                    } label: {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.78))
                            .frame(width: 28, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Scan QR with camera")

                    Button {
                        closePopover()
                        navigation.showSettings(tab: .accounts)
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.78))
                            .frame(width: 28, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(",", modifiers: .command)
                    .help("Settings (⌘,)")

                    Menu {
                        if let update = updates.available {
                            Button("KeyTick \(update.version) Is Available…") {
                                closePopover()
                                NSWorkspace.shared.open(update.pageURL)
                            }
                            Divider()
                        }
                        Button("Settings…") {
                            closePopover()
                            navigation.showSettings(tab: .accounts)
                        }
                        Button("Scan QR with Camera…") {
                            closePopover()
                            navigation.showSettings(tab: .import, openCamera: true)
                        }
                        Button("Read QR from Screen…") {
                            closePopover()
                            navigation.showSettings(tab: .import, scanScreen: true)
                        }
                        Button("Import from File…") {
                            closePopover()
                            navigation.showSettings(tab: .import)
                        }
                        Button("Export…") {
                            closePopover()
                            navigation.showSettings(tab: .export)
                        }
                        Button("Add Account…") {
                            closePopover()
                            navigation.showSettings(tab: .accounts, openAddSheet: true)
                        }
                        Divider()
                        Button("About KeyTick") {
                            closePopover()
                            navigation.showSettings(tab: .about)
                        }
                        Divider()
                        if lock.isEnabled {
                            Button("Lock Now") {
                                closePopover()
                                lock.lockNow()
                            }
                        }
                        Button("Quit KeyTick") {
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
                    .help("More")
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .liquidGlass(in: Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 7)
        .padding(.bottom, 12)
    }

    private var footerStatusText: String {
        if copiedAccountID != nil {
            return String(localized: "Copied ✓")
        }
        if store.accounts.isEmpty {
            return "KeyTick · AlpWare Studio"
        }
        let count = sections.reduce(0) { $0 + $1.accounts.count }
        if !isSearching {
            return accountCountText(count)
        }
        return count == 1 ? String(localized: "1 result") : String(localized: "\(count) results")
    }

    // MARK: - Actions

    /// The system dialog takes focus and thereby closes the popover, so bring it back.
    private func unlock() {
        guard !lock.isAuthenticating else { return }
        Task {
            guard await lock.unlock() else { return }
            QuickPanel.shared.open()
        }
    }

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
        alert.messageText = String(localized: "Delete “\(account.displayTitle)”?")
        alert.informativeText = String(localized: "The secret key is permanently removed from Keychain. If 2FA is still on for this account, you may be locked out.")
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Delete")).hasDestructiveAction = true
        if alert.runModal() == .alertSecondButtonReturn {
            store.deleteAccount(account)
        }
    }

    private func closePopover() {
        if isQuickPanel {
            QuickPanel.shared.close()
            return
        }
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(25))
            if let hostWindow, hostWindow.isVisible {
                hostWindow.orderOut(nil)
            }
        }
    }
}
