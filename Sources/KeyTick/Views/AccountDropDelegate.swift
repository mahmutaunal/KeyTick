//
//  AccountDropDelegate.swift
//  KeyTick
//
//  Drag-and-drop reordering across sections with a live insertion line.
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI
import UniformTypeIdentifiers

/// Where the dragged accounts would land. `before == nil` means the end of the section.
struct AccountDropTarget: Equatable {
    let section: AccountSection.Kind
    let before: UUID?
}

struct AccountDropDelegate: DropDelegate {
    static let contentType = UTType.text

    let section: AccountSection
    /// The card under the pointer, or nil for the section header / empty area.
    let account: OTPAccount?
    let cardHeight: CGFloat
    @Binding var draggedIDs: Set<UUID>
    @Binding var target: AccountDropTarget?
    let onMove: (Set<UUID>, AccountDropTarget) -> Void

    private func resolve(_ info: DropInfo) -> AccountDropTarget {
        guard let account else {
            return AccountDropTarget(section: section.kind, before: nil)
        }
        if info.location.y < cardHeight / 2 {
            return AccountDropTarget(section: section.kind, before: account.id)
        }
        let index = section.accounts.firstIndex { $0.id == account.id } ?? 0
        let next = index + 1 < section.accounts.count ? section.accounts[index + 1].id : nil
        return AccountDropTarget(section: section.kind, before: next)
    }

    func validateDrop(info: DropInfo) -> Bool { !draggedIDs.isEmpty }

    func dropEntered(info: DropInfo) { target = resolve(info) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        let resolved = resolve(info)
        if target != resolved { target = resolved }
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) { target = nil }

    func performDrop(info: DropInfo) -> Bool {
        let ids = draggedIDs
        let destination = resolve(info)
        draggedIDs = []
        target = nil
        guard !ids.isEmpty else { return false }
        onMove(ids, destination)
        return true
    }
}
