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
    var onDidResignKey: () -> Void

    func makeNSView(context: Context) -> ObserverNSView {
        let view = ObserverNSView()
        view.onAttach = onAttach
        view.onDidBecomeKey = onDidBecomeKey
        view.onDidResignKey = onDidResignKey
        return view
    }

    func updateNSView(_ nsView: ObserverNSView, context: Context) {
        nsView.onAttach = onAttach
        nsView.onDidBecomeKey = onDidBecomeKey
        nsView.onDidResignKey = onDidResignKey
    }

    final class ObserverNSView: NSView {
        var onAttach: ((NSWindow) -> Void)?
        var onDidBecomeKey: (() -> Void)?
        var onDidResignKey: (() -> Void)?

        private weak var observedWindow: NSWindow?
        nonisolated(unsafe) private var keyObserver: NSObjectProtocol?
        nonisolated(unsafe) private var resignObserver: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            unregisterObservers()

            guard let window = self.window else {
                observedWindow = nil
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

            resignObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.onDidResignKey?()
                }
            }

            if window.isKeyWindow {
                Task { @MainActor [weak self] in
                    self?.onDidBecomeKey?()
                }
            }
        }

        private func unregisterObservers() {
            if let keyObserver {
                NotificationCenter.default.removeObserver(keyObserver)
                self.keyObserver = nil
            }
            if let resignObserver {
                NotificationCenter.default.removeObserver(resignObserver)
                self.resignObserver = nil
            }
        }

        deinit {
            if let keyObserver {
                NotificationCenter.default.removeObserver(keyObserver)
            }
            if let resignObserver {
                NotificationCenter.default.removeObserver(resignObserver)
            }
        }
    }
}
