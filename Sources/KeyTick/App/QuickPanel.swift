//
//  QuickPanel.swift
//  KeyTick
//
//  SwiftUI offers no way to open a `MenuBarExtra` from code, so the global shortcut
//  shows the same content in a panel of its own, right below the menu bar icon.
//  AlpWare Studio — © 2026
//

import AppKit
import SwiftUI

@MainActor
final class QuickPanel: NSObject, NSWindowDelegate {
    static let shared = QuickPanel()

    /// Set once at launch.
    var makeContent: (() -> AnyView)?
    /// The window of the `MenuBarExtra`, once it has been opened.
    weak var menuWindow: NSWindow?

    private var panel: NSPanel?
    private var topLeft: NSPoint = .zero

    var isOpen: Bool { panel?.isVisible ?? false }

    func toggle() {
        if isOpen {
            close()
        } else if let menuWindow, menuWindow.isVisible {
            menuWindow.orderOut(nil)
        } else {
            open()
        }
    }

    func open() {
        guard !isOpen, menuWindow?.isVisible != true, let makeContent else { return }

        // Built fresh each time, so it never reopens with an old search.
        let controller = NSHostingController(rootView: makeContent())
        controller.sizingOptions = .preferredContentSize
        let panel = KeyPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentViewController = controller
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false
        panel.title = "KeyTick"
        self.panel = panel

        panel.setContentSize(controller.view.fittingSize)
        topLeft = anchor(width: panel.frame.width)
        panel.setFrameTopLeftPoint(topLeft)
        panel.delegate = self
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel?.contentViewController = nil
        panel = nil
    }

    // MARK: - NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        Task {
            // A confirmation shown by the panel itself also takes key status.
            guard let panel, !panel.isKeyWindow, panel.attachedSheet == nil else { return }
            close()
        }
    }

    /// The list grows and shrinks downwards while searching.
    func windowDidResize(_ notification: Notification) {
        panel?.setFrameTopLeftPoint(topLeft)
    }

    // MARK: - Position

    private func anchor(width: CGFloat) -> NSPoint {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return .zero }
        let area = screen.visibleFrame
        // Every display has its own copy of the icon; without one, use the right corner.
        let icon = NSApp.windows.first {
            $0.className.contains("StatusBarWindow") && screen.frame.contains(NSPoint(x: $0.frame.midX, y: $0.frame.midY))
        }
        let centered = icon.map { $0.frame.midX - width / 2 } ?? area.maxX
        let x = min(max(centered, area.minX + 8), area.maxX - width - 8)
        return NSPoint(x: x, y: area.maxY - 4)
    }
}

private final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// The system draws this behind a `MenuBarExtra`; the panel has to bring its own.
struct PanelMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
