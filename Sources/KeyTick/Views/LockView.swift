//
//  LockView.swift
//  KeyTick
//
//  AlpWare Studio — © 2026
//

import KeyTickCore
import SwiftUI

struct LockView: View {
    @ObservedObject var lock: AppLock
    let onUnlock: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 60, height: 60)
                .background(Circle().fill(Color.accentColor.opacity(0.14)))
            Text("KeyTick is locked")
                .font(.headline)
            Button("Unlock", action: onUnlock)
                .liquidGlassButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(lock.isAuthenticating)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

extension Binding {
    /// Reads as "closed" while the app is locked, so sheets and alerts cannot cover the
    /// lock screen. They come back after unlocking.
    @MainActor
    func hidden(by lock: AppLock) -> Binding<Bool> where Value == Bool {
        Binding<Bool>(get: { !lock.isLocked && wrappedValue }, set: { if !lock.isLocked { wrappedValue = $0 } })
    }

    @MainActor
    func hidden<Item>(by lock: AppLock) -> Binding<Item?> where Value == Item? {
        Binding<Item?>(get: { lock.isLocked ? nil : wrappedValue }, set: { if !lock.isLocked { wrappedValue = $0 } })
    }
}
