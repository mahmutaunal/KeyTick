//
//  WindowObserver.swift
//  KeyTick
//
//  Bridges MenuBarExtra NSPanel/NSWindow lifecycle events into SwiftUI
//  so search auto-focus, Escape key, and reliable window dismissal work
//  consistently across macOS Sonoma, Sequoia, and newer releases.
//  AlpWare Studio — © 2026
//

import AppKit
import SwiftUI

struct WindowObserver: NSViewRepresentable {
    var onAttach: (NSWindow) -> Void
    var onDidBecomeKey: () -> Void
    /// False while the window is closed or fully covered, so work can pause.
    var onVisibilityChange: (Bool) -> Void

    func makeNSView(context: Context) -> ObserverNSView {
        let view = ObserverNSView()
        view.onAttach = onAttach
        view.onDidBecomeKey = onDidBecomeKey
        view.onVisibilityChange = onVisibilityChange
        return view
    }

    func updateNSView(_ nsView: ObserverNSView, context: Context) {
        nsView.onAttach = onAttach
        nsView.onDidBecomeKey = onDidBecomeKey
        nsView.onVisibilityChange = onVisibilityChange
    }

    final class ObserverNSView: NSView {
        var onAttach: ((NSWindow) -> Void)?
        var onDidBecomeKey: (() -> Void)?
        var onVisibilityChange: ((Bool) -> Void)?

        private weak var observedWindow: NSWindow?
        nonisolated(unsafe) private var keyObserver: NSObjectProtocol?
        nonisolated(unsafe) private var visibilityObserver: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            unregisterObservers()

            guard let window = self.window else {
                observedWindow = nil
                onVisibilityChange?(false)
                return
            }

            observedWindow = window
            onAttach?(window)

            keyObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didBecomeKeyNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.onDidBecomeKey?()
                }
            }

            visibilityObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.reportVisibility()
                }
            }

            Task { @MainActor [weak self] in
                self?.reportVisibility()
            }

            if window.isKeyWindow {
                Task { @MainActor [weak self] in
                    self?.onDidBecomeKey?()
                }
            }
        }

        private func reportVisibility() {
            onVisibilityChange?(observedWindow?.occlusionState.contains(.visible) ?? false)
        }

        private func unregisterObservers() {
            if let keyObserver {
                NotificationCenter.default.removeObserver(keyObserver)
                self.keyObserver = nil
            }
            if let visibilityObserver {
                NotificationCenter.default.removeObserver(visibilityObserver)
                self.visibilityObserver = nil
            }
        }

        deinit {
            if let keyObserver {
                NotificationCenter.default.removeObserver(keyObserver)
            }
            if let visibilityObserver {
                NotificationCenter.default.removeObserver(visibilityObserver)
            }
        }
    }
}
