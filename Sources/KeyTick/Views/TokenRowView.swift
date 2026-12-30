//
//  TokenRowView.swift
//  KeyTick
//
//  Floating Liquid Glass token card displaying luminous monogram orb,
//  service name, tabular 6-digit code, circular countdown ring, and
//  emerald glass morph confirmation ('Copied').
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct TokenRowView: View {
    @ObservedObject var store: AuthenticatorStore
    let clock: PopoverClock
    let account: OTPAccount
    let showSubtitle: Bool
    let isKeyboardSelected: Bool
    let isCopied: Bool
    let onTap: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    /// Local, so hovering redraws this row only.
    @State private var isHovered = false

    private var badgeColor: Color {
        AccentPalette.color(account.accentBucket)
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
                    TokenCodeView(
                        store: store,
                        clock: clock,
                        account: account
                    )
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .contentShape(cardShape)
        }
        .buttonStyle(.plain)
        .cardSurface(tint: glassTint, isHighlighted: isHighlighted || isCopied)
        .overlay(
            cardShape.strokeBorder(
                isCopied
                    ? Color.green.opacity(0.45)
                    : (isKeyboardSelected ? badgeColor.opacity(0.42) : Color.clear),
                lineWidth: 1.0
            )
        )
        .onHover { isHovered = $0 }
        .animation(.spring(response: 0.24, dampingFraction: 0.82), value: isCopied)
        .contextMenu {
            Button {
                onTap()
            } label: {
                Label("Copy Code", systemImage: "doc.on.doc")
            }

            Button {
                store.togglePin(account)
            } label: {
                Label(
                    account.isPinned ? String(localized: "Unpin") : String(localized: "Pin to Top"),
                    systemImage: account.isPinned ? "pin.slash" : "pin"
                )
            }

            if !store.groups.isEmpty {
                GroupAssignmentMenu(store: store, accountIDs: [account.id], currentGroupID: account.groupID)
            }

            Button {
                store.moveAccount(account, by: -1)
            } label: {
                Label("Move Up", systemImage: "arrow.up")
            }
            .disabled(!store.canMove(account, by: -1))

            Button {
                store.moveAccount(account, by: 1)
            } label: {
                Label("Move Down", systemImage: "arrow.down")
            }
            .disabled(!store.canMove(account, by: 1))

            Divider()

            Button {
                onEdit()
            } label: {
                Label("Edit…", systemImage: "pencil")
            }

            Button {
                Task {
                    if await DeviceAuthenticator.authorizeSecretAccess() {
                        store.copySecret(for: account)
                    }
                }
            } label: {
                Label("Copy Secret Key", systemImage: "key")
            }

            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete…", systemImage: "trash")
            }
        }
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
                    .offset(x: 2.5, y: -2.5)
            }
        }
    }

    private var copiedPill: some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
            Text("Copied")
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
}
