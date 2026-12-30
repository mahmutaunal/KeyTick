//
//  AccountsSettingsTab.swift
//  KeyTick
//
//  Account organizer: groups, drag-and-drop ordering, titles and bulk actions.
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct AccountsSettingsTab: View {
    private enum GroupEditor: Identifiable {
        /// Newly created group optionally receives these accounts.
        case create(assigning: Set<UUID>)
        case edit(OTPGroup)

        var id: String {
            switch self {
            case .create: return "create"
            case .edit(let group): return group.id.uuidString
            }
        }
    }

    private struct Toast: Equatable {
        let message: String
        /// Order to restore when the user taps "Undo".
        var undoOrder: [UUID]?
    }

    private static let cardHeight: CGFloat = 56

    @ObservedObject var store: AuthenticatorStore
    @ObservedObject var navigation: AppNavigationState
    @EnvironmentObject private var lock: AppLock

    @State private var searchText: String = ""
    @State private var showAddSheet: Bool = false
    @State private var editingAccount: OTPAccount?
    @State private var groupEditor: GroupEditor?
    @State private var groupPendingDeletion: OTPGroup?
    @State private var pendingDeletion: Set<UUID> = []
    @State private var isSelecting: Bool = false
    @State private var selection: Set<UUID> = []
    @State private var draggedIDs: Set<UUID> = []
    @State private var dropTarget: AccountDropTarget?
    @State private var toast: Toast?

    @Environment(\.colorScheme) private var colorScheme

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var sections: [AccountSection] {
        store.sections(query: searchText, includeEmptyGroups: !isSearching)
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            if let error = store.lastErrorMessage {
                errorBanner(error)
            }

            if store.accounts.isEmpty && store.groups.isEmpty {
                emptyState
            } else {
                searchRow
                if sections.isEmpty {
                    noMatches
                } else {
                    accountList
                }
            }
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if let toast { toastView(toast) }
                if isSelecting { selectionBar }
            }
            .padding(.bottom, 14)
        }
        .onAppear(perform: handleNavigationRequests)
        .onChange(of: navigation.openAddAccountOnAppear) { handleNavigationRequests() }
        .onChange(of: navigation.accountToEdit) { handleNavigationRequests() }
        .sheet(isPresented: $showAddSheet.hidden(by: lock)) {
            AccountEditorSheet(mode: .add, groups: store.groups) { draft in
                let account = try store.addAccount(
                    issuer: draft.issuer,
                    accountName: draft.accountName,
                    secretBase32: draft.secretBase32,
                    algorithm: draft.algorithm,
                    digits: draft.digits,
                    period: draft.period,
                    customTitle: draft.customTitle,
                    groupID: draft.groupID
                )
                showToast(String(localized: "\(account.displayTitle) added"))
            }
        }
        .sheet(item: $editingAccount.hidden(by: lock)) { account in
            AccountEditorSheet(mode: .edit(account), groups: store.groups) { draft in
                var updated = account
                updated.customTitle = OTPAccount.normalizedTitle(draft.customTitle)
                updated.issuer = draft.issuer
                updated.accountName = draft.accountName
                updated.groupID = draft.groupID
                updated.algorithm = draft.algorithm
                updated.digits = draft.digits
                updated.period = draft.period
                try store.updateAccount(
                    updated,
                    newSecretBase32: draft.secretBase32.isEmpty ? nil : draft.secretBase32
                )
                showToast(String(localized: "Changes saved"))
            }
        }
        .sheet(item: $groupEditor.hidden(by: lock)) { editor in
            switch editor {
            case .create(let ids):
                GroupEditorSheet(group: nil, suggestedColor: store.groups.count) { name, color in
                    let group = try store.addGroup(name: name, colorIndex: color)
                    if !ids.isEmpty {
                        store.assignGroup(group.id, to: ids)
                        endSelection()
                    }
                    showToast(String(localized: "Group “\(group.name)” is ready"))
                }
            case .edit(let group):
                GroupEditorSheet(group: group) { name, color in
                    var updated = group
                    updated.name = name
                    updated.colorIndex = color
                    try store.updateGroup(updated)
                }
            }
        }
        .confirmationDialog(
            pendingDeletion.count == 1 ? String(localized: "Delete account?") : String(localized: "Delete \(pendingDeletion.count) accounts?"),
            isPresented: Binding(get: { !pendingDeletion.isEmpty }, set: { if !$0 { pendingDeletion = [] } }).hidden(by: lock)
        ) {
            Button("Delete", role: .destructive) {
                let count = pendingDeletion.count
                store.deleteAccounts(pendingDeletion)
                pendingDeletion = []
                endSelection()
                if store.lastErrorMessage == nil { showToast(String(localized: "\(accountCountText(count)) deleted")) }
            }
            Button("Cancel", role: .cancel) { pendingDeletion = [] }
        } message: {
            Text("\(titles(of: pendingDeletion)) and the secret keys in Keychain will be permanently deleted.")
        }
        .confirmationDialog(
            "Delete group?",
            isPresented: Binding(get: { groupPendingDeletion != nil }, set: { if !$0 { groupPendingDeletion = nil } }).hidden(by: lock),
            presenting: groupPendingDeletion
        ) { group in
            Button("Delete Group", role: .destructive) { store.deleteGroup(group) }
            Button("Cancel", role: .cancel) {}
        } message: { group in
            Text("“\(group.name)” will be deleted. Its accounts are kept and move to “Other”.")
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Accounts")
                    .font(.title2.weight(.bold))
                Text("\(accountCountText(store.accounts.count)) · Drag to sort or group")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                groupEditor = .create(assigning: [])
            } label: {
                Label("New Group", systemImage: "folder.badge.plus")
            }
            .liquidGlassButton()

            Button {
                showAddSheet = true
            } label: {
                Label("New Account", systemImage: "plus")
            }
            .liquidGlassButton(prominent: true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    private var searchRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                TextField("Search title, service or group…", text: $searchText)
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
                    .help("Clear search")
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8.5)
            .liquidGlass(in: Capsule())

            Menu {
                Button("By Name (A → Z)") { sort(by: .title, message: String(localized: "Sorted by name")) }
                Button("Newest First") { sort(by: .newestFirst, message: String(localized: "Newest accounts moved to the top")) }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .fixedSize()
            .disabled(store.accounts.count < 2)

            Button(isSelecting ? String(localized: "Done") : String(localized: "Select")) {
                if isSelecting {
                    endSelection()
                } else {
                    withAnimation(.easeOut(duration: 0.15)) { isSelecting = true }
                }
            }
            .liquidGlassButton()
            .disabled(store.accounts.isEmpty)
            .help("Edit several accounts at once")
        }
        .padding(.horizontal, 20)
    }

    // MARK: - List

    private var accountList: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(sections) { section in
                    sectionHeader(section)
                    if section.accounts.isEmpty {
                        emptyGroupPlaceholder(section)
                    }
                    ForEach(section.accounts) { account in
                        accountCard(account, in: section)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
            .padding(.bottom, isSelecting ? 70 : 16)
            .animation(.easeOut(duration: 0.18), value: store.accounts)
        }
    }

    private func sectionHeader(_ section: AccountSection) -> some View {
        HStack(spacing: 7) {
            Image(systemName: section.iconName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(section.accentColor)
            Text(section.title)
                .font(.system(size: 12.5, weight: .semibold))
            Text("\(section.accounts.count)")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Spacer()
            if let group = section.group {
                Menu {
                    groupActions(group)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Group options")
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .frame(height: 30)
        .contentShape(Rectangle())
        .contextMenu {
            if let group = section.group { groupActions(group) }
        }
        .onDrop(of: [AccountDropDelegate.contentType], delegate: dropDelegate(section: section, account: nil))
    }

    @ViewBuilder
    private func groupActions(_ group: OTPGroup) -> some View {
        Button("Edit Name and Color…") { groupEditor = .edit(group) }
        Button("Move Group Up") { store.moveGroup(group, by: -1) }
            .disabled(store.groups.first?.id == group.id)
        Button("Move Group Down") { store.moveGroup(group, by: 1) }
            .disabled(store.groups.last?.id == group.id)
        Divider()
        Button("Delete Group…", role: .destructive) { groupPendingDeletion = group }
    }

    private func emptyGroupPlaceholder(_ section: AccountSection) -> some View {
        let isTargeted = dropTarget?.section == section.kind
        return Text("Drag accounts here")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(section.accentColor.opacity(isTargeted ? 0.16 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        section.accentColor.opacity(isTargeted ? 0.8 : 0.35),
                        style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                    )
            )
            .onDrop(of: [AccountDropDelegate.contentType], delegate: dropDelegate(section: section, account: nil))
    }

    private func accountCard(_ account: OTPAccount, in section: AccountSection) -> some View {
        let isSelected = selection.contains(account.id)
        return HStack(spacing: 11) {
            Image(systemName: isSelecting ? (isSelected ? "checkmark.circle.fill" : "circle") : "line.3.horizontal")
                .font(.system(size: isSelecting ? 16 : 12, weight: .medium))
                .foregroundStyle(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                .frame(width: 18)

            monogram(account)
            details(account, in: section)
            Spacer(minLength: 8)
            if !isSelecting { cardActions(account) }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.cardHeight)
        .cardSurface(tint: isSelected ? Color.accentColor.opacity(0.16) : nil)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .opacity(draggedIDs.contains(account.id) && dropTarget != nil ? 0.45 : 1)
        .overlay(alignment: .top) {
            if dropTarget == AccountDropTarget(section: section.kind, before: account.id) {
                insertionLine.offset(y: -5.5)
            }
        }
        .overlay(alignment: .bottom) {
            if section.accounts.last?.id == account.id,
               dropTarget == AccountDropTarget(section: section.kind, before: nil) {
                insertionLine.offset(y: 5.5)
            }
        }
        .onTapGesture(count: 2) {
            if !isSelecting { editingAccount = account }
        }
        .simultaneousGesture(TapGesture().onEnded {
            if isSelecting { selection.formSymmetricDifference([account.id]) }
        })
        .onDrag {
            // Dragging any selected card moves the whole selection.
            let ids = selection.contains(account.id) ? selection : [account.id]
            draggedIDs = ids
            let provider = NSItemProvider()
            provider.registerDataRepresentation(
                forTypeIdentifier: AccountDropDelegate.contentType.identifier,
                visibility: .ownProcess
            ) { completion in
                completion(Data(account.id.uuidString.utf8), nil)
                return nil
            }
            return provider
        }
        .onDrop(of: [AccountDropDelegate.contentType], delegate: dropDelegate(section: section, account: account))
        .contextMenu { accountMenu(account) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(account.displayTitle)
    }

    private var insertionLine: some View {
        Capsule()
            .fill(Color.accentColor)
            .frame(height: 3)
            .allowsHitTesting(false)
    }

    private func dropDelegate(section: AccountSection, account: OTPAccount?) -> AccountDropDelegate {
        AccountDropDelegate(
            section: section,
            account: account,
            cardHeight: Self.cardHeight,
            draggedIDs: $draggedIDs,
            target: $dropTarget
        ) { ids, target in
            store.moveAccounts(ids, to: target.section, before: target.before)
        }
    }

    private func monogram(_ account: OTPAccount) -> some View {
        let color = AccentPalette.color(account.accentBucket)
        return RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [color.opacity(colorScheme == .dark ? 0.34 : 0.24), color.opacity(0.10)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 34, height: 34)
            .overlay(
                Text(account.monogram)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
            )
    }

    private func details(_ account: OTPAccount, in section: AccountSection) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            HStack(spacing: 6) {
                Text(account.displayTitle)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)
                if section.kind == .pinned, let group = store.group(for: account) {
                    Text(group.name)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AccentPalette.color(group.colorIndex))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(AccentPalette.color(group.colorIndex).opacity(0.14)))
                }
                if !store.hasSecret(for: account) {
                    Text("Missing Key")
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
                // Only worth showing when it differs from what practically every service uses.
                if account.algorithm != .sha1 || account.digits != 6 || account.period != 30 {
                    Text("\(account.algorithm.displayName) · \(account.digits) digits · \(account.period) s")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .lineLimit(1)
        }
    }

    private func cardActions(_ account: OTPAccount) -> some View {
        HStack(spacing: 2) {
            iconButton("doc.on.doc", help: String(localized: "Copy code")) {
                if store.copyCode(for: account) != nil {
                    showToast(String(localized: "\(account.displayTitle) code copied"))
                }
            }
            iconButton(account.isPinned ? "pin.slash" : "pin", help: account.isPinned ? String(localized: "Unpin") : String(localized: "Pin to top")) {
                store.togglePin(account)
            }
            iconButton("pencil", help: String(localized: "Edit")) { editingAccount = account }
            Menu {
                accountMenu(account)
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More actions")
        }
        .foregroundStyle(.secondary)
    }

    private func iconButton(_ icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    @ViewBuilder
    private func accountMenu(_ account: OTPAccount) -> some View {
        Button("Edit…") { editingAccount = account }
        GroupAssignmentMenu(store: store, accountIDs: [account.id], currentGroupID: account.groupID) {
            groupEditor = .create(assigning: [account.id])
        }
        Button(account.isPinned ? String(localized: "Unpin") : String(localized: "Pin to Top")) { store.togglePin(account) }
        Divider()
        Button("Move Up") { store.moveAccount(account, by: -1) }
            .disabled(!store.canMove(account, by: -1))
        Button("Move Down") { store.moveAccount(account, by: 1) }
            .disabled(!store.canMove(account, by: 1))
        Divider()
        Button("Export…") { export([account.id]) }
        Button("Delete…", role: .destructive) { pendingDeletion = [account.id] }
    }

    // MARK: - Bulk selection

    private var selectionBar: some View {
        HStack(spacing: 8) {
            Button(selection.count == store.accounts.count ? String(localized: "Deselect All") : String(localized: "Select All")) {
                selection = selection.count == store.accounts.count ? [] : Set(store.accounts.map(\.id))
            }
            Text("\(selection.count) selected")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()
            Group {
                GroupAssignmentMenu(store: store, accountIDs: selection) {
                    groupEditor = .create(assigning: selection)
                }
                .fixedSize()
                Button("Pin") { store.setPinned(true, for: selection) }
                Button("Export…") { export(selection) }
                Button("Delete…", role: .destructive) { pendingDeletion = selection }
            }
            .disabled(selection.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .liquidGlass(in: Capsule())
        .padding(.horizontal, 20)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func endSelection() {
        withAnimation(.easeOut(duration: 0.15)) {
            isSelecting = false
            selection = []
        }
    }

    // MARK: - States

    private var noMatches: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text("No accounts match “\(searchText)”.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message).font(.callout)
            Spacer()
            Button(store.isVaultLoaded ? String(localized: "Dismiss") : String(localized: "Try Again")) {
                if store.isVaultLoaded {
                    store.lastErrorMessage = nil
                } else {
                    store.reload()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.14)))
        .padding(.horizontal, 20)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 68, height: 68)
                .liquidGlass(
                    in: Circle(),
                    tint: Color.accentColor.opacity(0.14)
                )

            VStack(spacing: 4) {
                Text("No accounts yet")
                    .font(.headline)
                Text("Show the Google Authenticator export QR code to the camera, or add an account manually.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }

            LiquidGlassContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button("Scan with Camera") {
                        navigation.openCameraOnAppear = true
                        navigation.selectedSettingsTab = .import
                    }
                    .liquidGlassButton(prominent: true)

                    Button("Add Manually") {
                        showAddSheet = true
                    }
                    .liquidGlassButton()
                }
            }
        }
        .padding(36)
        .frame(maxWidth: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func toastView(_ toast: Toast) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(toast.message)
                .font(.callout.weight(.semibold))
            if let order = toast.undoOrder {
                Button("Undo") {
                    store.restoreOrder(order)
                    withAnimation { self.toast = nil }
                }
                .buttonStyle(.link)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .liquidGlass(in: Capsule(), tint: Color.green.opacity(0.18))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: - Actions

    private func handleNavigationRequests() {
        if navigation.openAddAccountOnAppear {
            navigation.openAddAccountOnAppear = false
            showAddSheet = true
        }
        if let id = navigation.accountToEdit {
            navigation.accountToEdit = nil
            editingAccount = store.accounts.first { $0.id == id }
        }
    }

    private func sort(by rule: AccountSortRule, message: String) {
        let previous = store.accounts.map(\.id)
        store.sortAllAccounts(by: rule)
        showToast(message, undoOrder: previous)
    }

    private func export(_ ids: Set<UUID>) {
        navigation.exportSelection = ids
        navigation.selectedSettingsTab = .export
    }

    private func titles(of ids: Set<UUID>) -> String {
        let names = store.accounts.filter { ids.contains($0.id) }.map { "“\($0.displayTitle)”" }
        guard names.count > 3 else { return names.joined(separator: ", ") }
        return names.prefix(3).joined(separator: ", ") + String(localized: " and \(names.count - 3) more")
    }

    private func showToast(_ message: String, undoOrder: [UUID]? = nil) {
        let next = Toast(message: message, undoOrder: undoOrder)
        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
            toast = next
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(undoOrder == nil ? 2.2 : 6))
            if toast == next {
                withAnimation(.easeOut(duration: 0.2)) { toast = nil }
            }
        }
    }
}
