//
//  ImportSettingsTab.swift
//  KeyTick
//
//  Liquid Glass bulk importer supporting:
//  - Single or multiple QR code images (PNG/JPG/HEIC/TIFF/PDF) via file picker,
//    drag & drop, or clipboard image paste
//  - Google Authenticator batch export (`otpauth-migration://offline?data=...`)
//  - Ente Auth plain-text & JSON export (`otpauth://totp/...`)
//  AlpWare Studio — © 2026
//

import AppKit
import KeyTickCore
import SwiftUI
import UniformTypeIdentifiers

struct ImportSettingsTab: View {
    @ObservedObject var store: AuthenticatorStore
    @ObservedObject var navigation: AppNavigationState
    @EnvironmentObject private var lock: AppLock

    @State private var showCamera: Bool = false
    @State private var lockedBackup: LockedBackup?
    /// Backups still waiting for their password when several were picked at once.
    @State private var queuedBackups: [LockedBackup] = []
    @State private var targetGroupID: UUID?
    @State private var stagedEntries: [ImportedOTPEntry] = []
    @State private var warnings: [String] = []
    @State private var rawPasteText: String = ""
    @State private var showPasteEditor: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var statusBanner: StatusBanner?

    @Environment(\.colorScheme) private var colorScheme

    private struct LockedBackup: Identifiable {
        let id = UUID()
        let filename: String
        let data: Data
    }

    private struct StatusBanner: Equatable {
        enum Kind { case success, error, info }
        let kind: Kind
        let text: String
    }

    private var selectedImportableCount: Int {
        stagedEntries.filter { $0.isSelected && $0.status.isImportable }.count
    }

    var body: some View {
        VStack(spacing: 10) {
            // Header
            VStack(alignment: .leading, spacing: 3) {
                Text("Import")
                    .font(.title2.weight(.bold))
                Text("Show the QR code on your phone to the camera, or choose an image, backup or text file.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 18)

            if let statusBanner {
                bannerView(statusBanner)
                    .padding(.horizontal, 20)
            }

            if stagedEntries.isEmpty {
                cameraCard
                    .padding(.horizontal, 20)
                dropZone
                    .padding(.horizontal, 20)
            }

            // Liquid Glass action button cluster
            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    if !stagedEntries.isEmpty {
                        Button {
                            showCamera = true
                        } label: {
                            Label("Camera", systemImage: "camera.viewfinder")
                        }
                        .liquidGlassButton()
                    }

                    Button {
                        pickQRFiles()
                    } label: {
                        Label("QR Image", systemImage: "photo")
                    }
                    .liquidGlassButton()

                    Button {
                        readQRFromScreen()
                    } label: {
                        Label("Screen", systemImage: "display")
                    }
                    .liquidGlassButton()
                    .help("Finds QR codes visible on your screen")

                    Button {
                        readQRFromClipboard()
                    } label: {
                        Label("Clipboard", systemImage: "doc.on.clipboard")
                    }
                    .liquidGlassButton()

                    Button {
                        pickTextFiles()
                    } label: {
                        Label("File", systemImage: "doc.text")
                    }
                    .liquidGlassButton()

                    Button {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                            showPasteEditor.toggle()
                        }
                    } label: {
                        Label("Paste", systemImage: "text.cursor")
                    }
                    .liquidGlassButton(prominent: showPasteEditor)

                    Spacer()
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 20)

            if showPasteEditor {
                pasteEditorView
                    .padding(.horizontal, 20)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if !warnings.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                            Text(warning)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
            }

            // Preview / staging list
            if stagedEntries.isEmpty {
                VStack(spacing: 9) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("Supported Formats")
                        .font(.callout.weight(.semibold))
                    Text("Google Authenticator QR · KeyTick backup (.keytick) · Ente Auth .txt & .json · otpauth://totp/ links")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(26)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            } else {
                stagedPreviewList
            }
        }
        .onAppear(perform: handleNavigationRequests)
        .onChange(of: navigation.openCameraOnAppear) { handleNavigationRequests() }
        .onChange(of: navigation.scanScreenOnAppear) { handleNavigationRequests() }
        .sheet(isPresented: $showCamera.hidden(by: lock)) {
            CameraScannerSheet { payloads in
                applyBatchResult(
                    ImportParser.parsePayloads(
                        payloads,
                        sourceLabel: String(localized: "Camera"),
                        existingSignatures: store.duplicateSignatures
                    )
                )
            }
        }
        .sheet(item: $lockedBackup.hidden(by: lock), onDismiss: openNextBackup) { backup in
            BackupPasswordSheet(mode: .open(filename: backup.filename)) { password in
                applyBatchResult(
                    try EncryptedBackup.decrypt(
                        backup.data,
                        password: password,
                        existingSignatures: store.duplicateSignatures
                    )
                )
            }
        }
    }

    private func handleNavigationRequests() {
        if navigation.openCameraOnAppear {
            navigation.openCameraOnAppear = false
            showCamera = true
        }
        if navigation.scanScreenOnAppear {
            navigation.scanScreenOnAppear = false
            readQRFromScreen()
        }
    }

    private func readQRFromScreen() {
        Task {
            do {
                let payloads = try await ScreenQRReader.read()
                guard !payloads.isEmpty else {
                    statusBanner = StatusBanner(kind: .info, text: String(localized: "No QR code is visible on the screen. Open it and try again."))
                    return
                }
                applyBatchResult(
                    ImportParser.parsePayloads(
                        payloads,
                        sourceLabel: String(localized: "Screen"),
                        existingSignatures: store.duplicateSignatures
                    )
                )
            } catch ScreenQRReader.ReadError.permissionNeeded {
                statusBanner = StatusBanner(
                    kind: .error,
                    text: String(localized: "Allow KeyTick in System Settings → Privacy & Security → Screen Recording, then reopen the app.")
                )
            } catch {
                statusBanner = StatusBanner(kind: .error, text: error.localizedDescription)
            }
        }
    }

    private func openNextBackup() {
        guard !lock.isLocked, !queuedBackups.isEmpty else { return }
        lockedBackup = queuedBackups.removeFirst()
    }

    // MARK: - Subviews

    private var cameraCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 50, height: 50)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.accentColor.opacity(0.15))
                )
            VStack(alignment: .leading, spacing: 3) {
                Text("Transfer from Google Authenticator by camera")
                    .font(.callout.weight(.semibold))
                Text("On the phone: Menu → Transfer accounts → Export accounts. Show the QR code to your Mac's camera; no screenshot needed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            Spacer(minLength: 10)
            Button("Open Camera") { showCamera = true }
                .liquidGlassButton(prominent: true)
        }
        .padding(14)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 18, style: .continuous),
            tint: Color.accentColor.opacity(0.08)
        )
    }

    private var dropZone: some View {
        VStack(spacing: 7) {
            Image(systemName: isDropTargeted ? "arrow.down.doc.fill" : "qrcode")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(isDropTargeted ? Color.accentColor : Color.primary.opacity(0.75))
                .frame(width: 48, height: 48)
                .liquidGlass(
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous),
                    tint: isDropTargeted ? Color.accentColor.opacity(0.24) : nil
                )

            Text("Drop images, backups or text files here")
                .font(.callout.weight(.semibold))
            Text("QR codes are read entirely on your Mac, offline.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 18, style: .continuous),
            tint: isDropTargeted ? Color.accentColor.opacity(colorScheme == .dark ? 0.20 : 0.12) : nil
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? Color.accentColor.opacity(0.75) : Color.primary.opacity(0.14),
                    style: StrokeStyle(lineWidth: isDropTargeted ? 1.8 : 1, dash: [6, 5])
                )
        )
        .scaleEffect(isDropTargeted ? 1.01 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isDropTargeted)
        .onDrop(of: [.fileURL, .image, .text, .plainText], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private var pasteEditorView: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $rawPasteText)
                .font(.system(size: 11.5, design: .monospaced))
                .scrollContentBackground(.hidden)
                .frame(height: 82)
                .padding(8)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack {
                Text("Paste one otpauth:// or otpauth-migration:// link per line.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Clear") {
                    rawPasteText = ""
                }
                .liquidGlassButton()
                .controlSize(.small)
                Button("Read") {
                    let result = ImportParser.parseText(
                        rawPasteText,
                        sourceLabel: String(localized: "Pasted text"),
                        existingSignatures: store.duplicateSignatures
                    )
                    applyBatchResult(result)
                }
                .liquidGlassButton(prominent: true)
                .controlSize(.small)
                .disabled(rawPasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var stagedPreviewList: some View {
        VStack(spacing: 8) {
            ScrollView(.vertical, showsIndicators: false) {
                LiquidGlassContainer(spacing: 6) {
                    LazyVStack(spacing: 6) {
                        ForEach($stagedEntries) { $entry in
                            HStack(spacing: 10) {
                                Toggle("", isOn: $entry.isSelected)
                                    .labelsHidden()
                                    .disabled(!entry.status.isImportable)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.displayTitle)
                                        .font(.system(size: 13, weight: .semibold))
                                    HStack(spacing: 6) {
                                        if let groupName = entry.groupName {
                                            Label(groupName, systemImage: "folder")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        if !entry.accountName.isEmpty && entry.accountName != entry.displayTitle {
                                            Text(entry.accountName)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        if entry.status.isImportable {
                                            Text("\(entry.algorithm.displayName) · \(entry.digits) digits · \(entry.period) s")
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                        }
                                        if !entry.sourceLabel.isEmpty {
                                            Text("· \(entry.sourceLabel)")
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                }

                                Spacer()

                                statusBadge(for: entry.status)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .cardSurface(cornerRadius: 12)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 2)
                }
            }

            // Floating action footer bar
            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button("Select All") {
                        for index in stagedEntries.indices where stagedEntries[index].status == .ready {
                            stagedEntries[index].isSelected = true
                        }
                    }
                    .liquidGlassButton()
                    .controlSize(.small)

                    Button("Select None") {
                        for index in stagedEntries.indices {
                            stagedEntries[index].isSelected = false
                        }
                    }
                    .liquidGlassButton()
                    .controlSize(.small)

                    Button("Close List") {
                        stagedEntries = []
                        warnings = []
                        statusBanner = nil
                    }
                    .liquidGlassButton()
                    .controlSize(.small)

                    Spacer()

                    if !store.groups.isEmpty {
                        Picker("Group", selection: $targetGroupID) {
                            Text("No group").tag(UUID?.none)
                            ForEach(store.groups) { group in
                                Text(group.name).tag(Optional(group.id))
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(maxWidth: 120)
                        .help("Group for the imported accounts")
                    }

                    Button {
                        commitImport()
                    } label: {
                        Label("Import \(accountCountText(selectedImportableCount))", systemImage: "checkmark.circle")
                    }
                    .liquidGlassButton(prominent: true)
                    .disabled(selectedImportableCount == 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .liquidGlass(in: Capsule())
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
    }

    @ViewBuilder
    private func statusBadge(for status: ImportedOTPEntry.Status) -> some View {
        switch status {
        case .ready:
            Text("New")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.green)
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Color.green.opacity(0.16)))
                .overlay(Capsule().strokeBorder(Color.green.opacity(0.32), lineWidth: 0.6))
        case .duplicate:
            Text("Existing")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.orange)
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Color.orange.opacity(0.16)))
                .overlay(Capsule().strokeBorder(Color.orange.opacity(0.32), lineWidth: 0.6))
        case .skipped(let reason):
            Text(reason)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
        case .invalid(let reason):
            Text(reason)
                .font(.caption2)
                .foregroundStyle(.red)
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Color.red.opacity(0.14)))
                .lineLimit(1)
        }
    }

    private func bannerView(_ banner: StatusBanner) -> some View {
        let color: Color = {
            switch banner.kind {
            case .success: return .green
            case .error: return .red
            case .info: return .accentColor
            }
        }()
        let icon: String = {
            switch banner.kind {
            case .success: return "checkmark.circle.fill"
            case .error: return "xmark.octagon.fill"
            case .info: return "info.circle.fill"
            }
        }()

        return HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(color)
            Text(banner.text)
                .font(.callout.weight(.medium))
            Spacer()
            if banner.kind == .success {
                Button("Organize Accounts") {
                    navigation.selectedSettingsTab = .accounts
                }
                .liquidGlassButton()
                .controlSize(.small)
            }
            Button {
                statusBanner = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 12, style: .continuous),
            tint: color.opacity(0.14)
        )
    }

    // MARK: - Actions

    private func pickQRFiles() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose QR Code Image")
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .png, .jpeg, .heic, .tiff, .pdf]

        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        processFiles(panel.urls)
    }

    private func pickTextFiles() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose Exported File (KeyTick / Ente Auth / Google Auth)")
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.plainText, .json, .text, .data]

        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        processFiles(panel.urls)
    }

    private func readQRFromClipboard() {
        if let image = store.clipboard.readImageFromClipboard() {
            let payloads = QRCodeScanner.scanImage(image)
            guard !payloads.isEmpty else {
                statusBanner = StatusBanner(kind: .info, text: String(localized: "No QR code found in the clipboard image."))
                return
            }
            let result = ImportParser.parsePayloads(
                payloads,
                sourceLabel: String(localized: "Clipboard QR"),
                existingSignatures: store.duplicateSignatures
            )
            applyBatchResult(result)
            return
        }

        if let text = store.clipboard.readStringFromClipboard(), !text.isEmpty {
            let result = ImportParser.parseText(
                text,
                sourceLabel: String(localized: "Clipboard text"),
                existingSignatures: store.duplicateSignatures
            )
            applyBatchResult(result)
            return
        }

        statusBanner = StatusBanner(kind: .info, text: String(localized: "The clipboard has no QR image or link to read."))
    }

    private final class URLCollector: @unchecked Sendable {
        private let lock = NSLock()
        private var urls: [URL] = []

        func append(_ url: URL) {
            lock.lock()
            urls.append(url)
            lock.unlock()
        }

        func snapshot() -> [URL] {
            lock.lock()
            defer { lock.unlock() }
            return urls
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        let collector = URLCollector()
        let group = DispatchGroup()

        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                group.enter()
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    if let data = item as? Data,
                       let url = URL(dataRepresentation: data, relativeTo: nil) {
                        collector.append(url)
                    } else if let url = item as? URL {
                        collector.append(url)
                    }
                }
            }
        }

        if accepted {
            group.notify(queue: .main) {
                self.processFiles(collector.snapshot())
            }
            return true
        }

        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                if let text = item as? String {
                    Task { @MainActor in
                        let result = ImportParser.parseText(
                            text,
                            sourceLabel: String(localized: "Dropped text"),
                            existingSignatures: store.duplicateSignatures
                        )
                        applyBatchResult(result)
                    }
                }
            }
        }
        return accepted
    }

    private func processFiles(_ urls: [URL]) {
        let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "heif", "webp", "tiff", "tif", "bmp", "gif", "pdf"]
        var combinedEntries: [ImportedOTPEntry] = []
        var combinedWarnings: [String] = []

        let imageURLs = urls.filter { imageExtensions.contains($0.pathExtension.lowercased()) }
        let textURLs = urls.filter { !imageExtensions.contains($0.pathExtension.lowercased()) }

        var existing = store.duplicateSignatures

        if !imageURLs.isEmpty {
            let outcome = QRCodeScanner.scanFiles(at: imageURLs)
            combinedWarnings.append(contentsOf: outcome.warnings)
            if !outcome.payloads.isEmpty {
                let parsed = ImportParser.parsePayloads(
                    outcome.payloads,
                    sourceLabel: String(localized: "QR code"),
                    existingSignatures: existing
                )
                combinedEntries.append(contentsOf: parsed.entries)
                combinedWarnings.append(contentsOf: parsed.warnings)
                for entry in parsed.entries where entry.status == .ready {
                    existing.insert(DuplicateSignature(secretBase32: entry.secretBase32, issuer: entry.issuer, accountName: entry.accountName))
                }
            }
        }

        for url in textURLs {
            do {
                let data = try Data(contentsOf: url)
                if EncryptedBackup.isBackup(data) {
                    queuedBackups.append(LockedBackup(filename: url.lastPathComponent, data: data))
                    continue
                }
                let parsed = try ImportParser.parseFile(at: url, existingSignatures: existing)
                combinedEntries.append(contentsOf: parsed.entries)
                combinedWarnings.append(contentsOf: parsed.warnings)
                for entry in parsed.entries where entry.status == .ready {
                    existing.insert(DuplicateSignature(secretBase32: entry.secretBase32, issuer: entry.issuer, accountName: entry.accountName))
                }
            } catch {
                combinedWarnings.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        if !combinedEntries.isEmpty || !combinedWarnings.isEmpty || queuedBackups.isEmpty {
            applyBatchResult(ImportBatchResult(entries: combinedEntries, warnings: combinedWarnings))
        }
        openNextBackup()
    }

    /// Adds to whatever is already waiting in the preview, so codes can be collected
    /// from several scans or files before importing.
    private func applyBatchResult(_ result: ImportBatchResult) {
        let staged = Set(stagedEntries.filter { $0.status.isImportable }.map(\.signature))
        stagedEntries += result.entries.filter { !$0.status.isImportable || !staged.contains($0.signature) }
        warnings = result.warnings

        if result.entries.isEmpty {
            statusBanner = StatusBanner(
                kind: .info,
                text: result.warnings.first ?? String(localized: "No accounts to import were found.")
            )
        } else {
            statusBanner = StatusBanner(
                kind: .info,
                text: String(localized: "\(result.readyCount) new · \(result.duplicateCount) existing · \(result.skippedCount) skipped · \(result.invalidCount) invalid")
            )
        }
    }

    private var validTargetGroupID: UUID? {
        store.groups.contains { $0.id == targetGroupID } ? targetGroupID : nil
    }

    private func commitImport() {
        do {
            let importedCount = try store.importEntries(stagedEntries, intoGroup: validTargetGroupID)
            stagedEntries = []
            warnings = []
            rawPasteText = ""
            statusBanner = StatusBanner(
                kind: .success,
                text: String(localized: "\(accountCountText(importedCount)) imported into the macOS Keychain.")
            )
        } catch {
            statusBanner = StatusBanner(
                kind: .error,
                text: error.localizedDescription
            )
        }
    }
}
