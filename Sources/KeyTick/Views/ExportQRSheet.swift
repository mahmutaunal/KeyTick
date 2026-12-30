//
//  ExportQRSheet.swift
//  KeyTick
//
//  Shows accounts as QR codes that a phone can scan straight from the screen.
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct ExportQRSheet: View {
    enum Format: Hashable {
        case google
        case single
    }

    private struct Page {
        let title: String
        let subtitle: String
        let image: CGImage?
    }

    let items: [ExportItem]

    @Environment(\.dismiss) private var dismiss
    @State private var format: Format
    @State private var index = 0
    @State private var pages: [Page] = []

    init(items: [ExportItem]) {
        self.items = items
        let hasGoogleCompatible = items.contains { GoogleAuthMigrationEncoder.supports($0.account) }
        _format = State(initialValue: items.count > 1 && hasGoogleCompatible ? .google : .single)
    }

    private var unsupported: [ExportItem] {
        items.filter { !GoogleAuthMigrationEncoder.supports($0.account) }
    }

    private var unsupportedTitles: String {
        unsupported.map(\.account.displayTitle).joined(separator: ", ")
    }

    var body: some View {
        VStack(spacing: 14) {
            Picker("Format", selection: $format) {
                Text("Google Authenticator (bulk)").tag(Format.google)
                Text("One by one (any app)").tag(Format.single)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(unsupported.count == items.count)

            if pages.indices.contains(index) {
                pageView(pages[index])
            }

            if format == .google, !unsupported.isEmpty {
                Label(
                    "\(unsupportedTitles) cannot be moved in this format (custom period or digits). Use “One by one”.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(3)
            }

            HStack {
                Button { index -= 1 } label: { Label("Previous", systemImage: "chevron.left") }
                    .liquidGlassButton()
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .disabled(index == 0)
                Spacer()
                Text("\(index + 1) / \(max(pages.count, 1))")
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
                Spacer()
                if index + 1 < pages.count {
                    Button { index += 1 } label: { Label("Next", systemImage: "chevron.right") }
                        .liquidGlassButton(prominent: true)
                        .keyboardShortcut(.rightArrow, modifiers: [])
                } else {
                    Button("Done") { dismiss() }
                        .liquidGlassButton(prominent: true)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 460)
        .onExitCommand { dismiss() }
        .onAppear(perform: rebuild)
        .onChange(of: format) { rebuild() }
    }

    private func pageView(_ page: Page) -> some View {
        VStack(spacing: 10) {
            if let image = page.image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 340, height: 340)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("QR code for \(page.title)")
            }
            Text(page.title)
                .font(.headline)
                .lineLimit(1)
            Text(page.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
        }
    }

    private func rebuild() {
        index = 0
        switch format {
        case .google:
            let supported = items.filter { GoogleAuthMigrationEncoder.supports($0.account) }
            let uris = GoogleAuthMigrationEncoder.makeURIs(for: items)
            pages = uris.enumerated().map { offset, uri in
                let start = offset * GoogleAuthMigrationEncoder.accountsPerCode
                let count = min(GoogleAuthMigrationEncoder.accountsPerCode, supported.count - start)
                return Page(
                    title: uris.count > 1 ? String(localized: "Code \(offset + 1) · \(accountCountText(count))") : accountCountText(count),
                    subtitle: String(localized: "Google Authenticator: Menu → Transfer accounts → Import accounts → Scan QR code"),
                    image: QRCodeGenerator.makeImage(for: uri)
                )
            }
        case .single:
            pages = items.map { item in
                Page(
                    title: item.account.displayTitle,
                    subtitle: item.account.displaySubtitle ?? String(localized: "Scan with any 2FA app"),
                    image: QRCodeGenerator.makeImage(
                        for: OTPAuthURI.makeURI(for: item.account, secretBase32: item.secretBase32)
                    )
                )
            }
        }
    }
}
