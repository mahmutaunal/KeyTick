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
        VStack(spacing: 18) {
            Spacer(minLength: 8)

            // Floating Liquid Glass hero badge
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.72, blue: 1.0).opacity(0.36),
                                    Color(red: 0.44, green: 0.36, blue: 1.0).opacity(0.18),
                                    Color.clear
                                ],
                                center: .center,
                                startRadius: 8,
                                endRadius: 72
                            )
                        )
                        .frame(width: 140, height: 140)
                        .blur(radius: 10)

                    if let appIcon = NSApp.applicationIconImage {
                        Image(nsImage: appIcon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 88, height: 88)
                            .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                            .shadow(color: .black.opacity(0.24), radius: 14, y: 6)
                    }
                }

                VStack(spacing: 4) {
                    Text(AppBranding.appName)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("Sürüm \(AppBranding.version) (\(AppBranding.build)) · Liquid Glass Edition")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .liquidGlass(in: Capsule(), variant: .clear, rimHighlight: 0.22)
                    Text("macOS için ultra hafif 2FA / TOTP menü çubuğu aracı")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
            }

            // Glass security cards
            LiquidGlassContainer(spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    featureCard(
                        icon: "lock.shield.fill",
                        color: Color(red: 0.24, green: 0.62, blue: 1.0),
                        title: "macOS Keychain Kasası",
                        subtitle: "Tüm gizli anahtarlar yerel macOS Keychain'de güvenle saklanır."
                    )
                    featureCard(
                        icon: "wifi.slash",
                        color: Color(red: 0.16, green: 0.80, blue: 0.56),
                        title: "%100 Çevrimdışı & Sıfır İzleme",
                        subtitle: "Ağ bağlantısı, bulut senkronizasyonu veya üçüncü parti kütüphane içermez."
                    )
                    featureCard(
                        icon: "bolt.fill",
                        color: Color(red: 1.0, green: 0.62, blue: 0.18),
                        title: "RFC 6238 & Apple CryptoKit",
                        subtitle: "SHA-1, SHA-256, SHA-512 ve 6/7/8 haneli TOTP standart desteği."
                    )
                }
                .frame(maxWidth: 440)
            }

            Spacer()

            VStack(spacing: 2) {
                Text("\(AppBranding.studioName) tarafından tasarlandı ve geliştirildi.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(AppBranding.copyright)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .liquidGlass(in: Capsule(), variant: .clear, rimHighlight: 0.18)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func featureCard(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(color.opacity(0.16))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.6)
                )

            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .liquidGlass(
            in: RoundedRectangle(cornerRadius: 14, style: .continuous),
            variant: .clear,
            rimHighlight: 0.22
        )
    }
}
