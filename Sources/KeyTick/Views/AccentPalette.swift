//
//  AccentPalette.swift
//  KeyTick
//
//  Shared accent colors for account monograms and groups.
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

enum AccentPalette {
    static let colors: [Color] = [
        Color(red: 0.22, green: 0.62, blue: 1.00),
        Color(red: 0.14, green: 0.78, blue: 0.60),
        Color(red: 0.62, green: 0.42, blue: 1.00),
        Color(red: 1.00, green: 0.56, blue: 0.20),
        Color(red: 0.96, green: 0.34, blue: 0.54),
        Color(red: 0.16, green: 0.76, blue: 0.88),
        Color(red: 0.50, green: 0.74, blue: 0.22),
        Color(red: 0.48, green: 0.56, blue: 0.76)
    ]
    static let names = [String(localized: "Blue"), String(localized: "Green"), String(localized: "Purple"), String(localized: "Orange"), String(localized: "Pink"), String(localized: "Turquoise"), String(localized: "Lime"), String(localized: "Gray")]

    static func color(_ index: Int) -> Color {
        colors[max(0, index) % colors.count]
    }
}

extension AccountSection {
    var accentColor: Color {
        switch kind {
        case .pinned: return .orange
        case .group: return AccentPalette.color(group?.colorIndex ?? 0)
        case .ungrouped: return .secondary
        }
    }

    var iconName: String {
        switch kind {
        case .pinned: return "pin.fill"
        case .group: return "folder.fill"
        case .ungrouped: return "tray.fill"
        }
    }
}

/// "Move to Group" submenu shared by every account context menu.
struct GroupAssignmentMenu: View {
    @ObservedObject var store: AuthenticatorStore
    let accountIDs: Set<UUID>
    var currentGroupID: UUID?
    var onCreateGroup: (() -> Void)?

    var body: some View {
        Menu {
            ForEach(store.groups) { group in
                Button {
                    store.assignGroup(group.id, to: accountIDs)
                } label: {
                    if group.id == currentGroupID {
                        Label(group.name, systemImage: "checkmark")
                    } else {
                        Text(group.name)
                    }
                }
            }
            if !store.groups.isEmpty {
                Divider()
                Button("Remove from Group") {
                    store.assignGroup(nil, to: accountIDs)
                }
            }
            if let onCreateGroup {
                Button("New Group…", action: onCreateGroup)
            }
        } label: {
            Label("Move to Group", systemImage: "folder")
        }
    }
}
