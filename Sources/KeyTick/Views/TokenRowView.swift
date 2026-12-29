//
//  TokenRowView.swift
//  KeyTick
//
//  Floating Liquid Glass token card displaying luminous monogram orb,
//  service name, tabular 6-digit code, circular countdown ring, and
//  emerald glass morph confirmation ('Kopyalandı').
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct TokenRowView: View {
    @ObservedObject var store: AuthenticatorStore
    let account: OTPAccount
    let code: String?
    let remainingSeconds: Int
    let remainingFraction: Double
    let showSubtitle: Bool
    let showSecondsInRing: Bool
    let isHovered: Bool
    let isKeyboardSelected: Bool
    let isCopied: Bool
    let onTap: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var badgeColor: Color {
        AccentPalette.color(account.accentBucket)
    }

    private var isExpiringSoon: Bool {
        remainingSeconds <= 5
    }

    private var isHighlighted: Bool {
        isHovered || isKeyboardSelected
    }

    private var glassTint: Color? {
        if isCopied {
            return Color.green.opacity(colorScheme == .dark ? 0.28 : 0.20)
        } else if isKeyboardSelected {
            return badgeColor.opacity(colorScheme == .dark ? 0.16 : 0.12)
        } else if isHovered {
            return badgeColor.opacity(colorScheme == .dark ? 0.11 : 0.08)
        } else {
            return nil
        }
    }

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        Button(action: onTap) {
            HStack(spacing: 11) {
                monogramOrb

                // Service name + optional account subtitle
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(account.displayTitle)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if showSubtitle, let subtitle = account.displaySubtitle {
                        Text(subtitle)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if isCopied {
                    copiedPill
                        .transition(.scale(scale: 0.88).combined(with: .opacity))
                } else {
                    HStack(spacing: 10) {
                        Text(formattedDisplayCode)
                            .font(.system(size: 18.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .tracking(0.3)
                            .foregroundStyle(isExpiringSoon ? Color(red: 1.0, green: 0.30, blue: 0.36) : Color.primary)
                            .contentTransition(.numericText())
                            .animation(.easeOut(duration: 0.16), value: code)

                        CountdownRingView(
                            fraction: remainingFraction,
                            remainingSeconds: remainingSeconds,
                            showNumber: showSecondsInRing
                        )
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .contentShape(cardShape)
        }
        .buttonStyle(.plain)
        .liquidGlass(
            in: cardShape,
            variant: isHighlighted || isCopied ? .regular : .clear,
            tint: glassTint,
            interactive: true,
            rimHighlight: isCopied ? 0.55 : (isHighlighted ? 0.34 : 0.14)
        )
        .overlay(
            cardShape.strokeBorder(
                isCopied
                    ? Color.green.opacity(0.45)
                    : (isKeyboardSelected ? badgeColor.opacity(0.42) : Color.clear),
                lineWidth: 1.0
            )
        )
        .scaleEffect(isCopied ? 0.992 : (isHighlighted ? 1.008 : 1.0))
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: isHighlighted)
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: isCopied)
        .contextMenu {
            Button {
                onTap()
            } label: {
                Label("Kodu Kopyala", systemImage: "doc.on.doc")
            }

            Button {
                store.togglePin(account)
            } label: {
                Label(
                    account.isPinned ? "Sabitlemeyi Kaldır" : "Üste Sabitle",
                    systemImage: account.isPinned ? "pin.slash" : "pin"
                )
            }

            if !store.groups.isEmpty {
                GroupAssignmentMenu(store: store, accountIDs: [account.id], currentGroupID: account.groupID)
            }

            Button {
                store.moveAccount(account, by: -1)
            } label: {
                Label("Yukarı Taşı", systemImage: "arrow.up")
            }
            .disabled(!store.canMove(account, by: -1))

            Button {
                store.moveAccount(account, by: 1)
            } label: {
                Label("Aşağı Taşı", systemImage: "arrow.down")
            }
            .disabled(!store.canMove(account, by: 1))

            Divider()

            Button {
                onEdit()
            } label: {
                Label("Düzenle…", systemImage: "pencil")
            }

            Button {
                store.copySecret(for: account)
            } label: {
                Label("Gizli Anahtarı Kopyala", systemImage: "key")
            }

            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Sil…", systemImage: "trash")
            }
        }
        .accessibilityLabel("\(account.displayTitle), kod \(code ?? "yok"), \(remainingSeconds) saniye kaldı")
    }

    private var monogramOrb: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: isCopied
                            ? [Color.green.opacity(0.36), Color.green.opacity(0.18)]
                            : [badgeColor.opacity(colorScheme == .dark ? 0.34 : 0.24), badgeColor.opacity(colorScheme == .dark ? 0.14 : 0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 34, height: 34)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            Color.white.opacity(colorScheme == .dark ? 0.22 : 0.55),
                            lineWidth: 0.75
                        )
                }
                .overlay {
                    if isCopied {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.green)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Text(account.monogram)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(isCopied ? .green : badgeColor)
                    }
                }
                .shadow(color: (isCopied ? Color.green : badgeColor).opacity(0.22), radius: 5, y: 2)

            if account.isPinned && !isCopied {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [badgeColor, Color.accentColor],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 8, height: 8)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.75), lineWidth: 1))
                    .shadow(color: badgeColor.opacity(0.45), radius: 3)
                    .offset(x: 2.5, y: -2.5)
            }
        }
    }

    private var copiedPill: some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
            Text("Kopyalandı")
                .font(.system(size: 12.5, weight: .semibold))
        }
        .foregroundStyle(.green)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.green.opacity(colorScheme == .dark ? 0.22 : 0.16))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.green.opacity(0.40), lineWidth: 0.75)
        )
    }

    private var formattedDisplayCode: String {
        guard let code else { return "••• •••" }
        return TOTPGenerator.formattedCode(code)
    }
}
