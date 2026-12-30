//
//  AboutSettingsTab.swift
//  KeyTick
//
//  Liquid Glass hero branding & security summary for KeyTick by AlpWare Studio.
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct AboutSettingsTab: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text(AppBranding.appName)
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Text("Version \(AppBranding.version)")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("A lightweight 2FA / TOTP menu bar app for macOS")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.bottom, 10)
            Link("Source code and license (GPL-3.0)", destination: UpdateInfo.repositoryURL)
            Text(AppBranding.copyright)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
