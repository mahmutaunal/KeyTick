//
//  ClipboardService.swift
//  KeyTick
//
//  Copies codes so that they stay on this Mac, out of clipboard histories, and
//  disappear again.
//  AlpWare Studio — © 2026
//

import AppKit

@MainActor
public final class ClipboardService {
    private let pasteboard: NSPasteboard
    private var clearTask: Task<Void, Never>?
    /// Set while a copied value is waiting to be cleared.
    private var pendingChangeCount: Int?

    public init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.clearIfUnchanged() }
        }
    }

    public func copySensitive(_ value: String, autoClearAfter seconds: TimeInterval?) {
        clearTask?.cancel()
        pendingChangeCount = nil

        // Without this, Universal Clipboard offers the code to the user's other Apple devices.
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        pasteboard.setString(value, forType: .string)
        // Tells clipboard managers (Maccy, Raycast…) not to keep it.
        for type in ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"] {
            pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType(type))
        }

        guard let seconds else { return }
        pendingChangeCount = pasteboard.changeCount
        clearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds), clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.clearIfUnchanged()
        }
    }

    /// Leaves the clipboard alone when something else was copied in the meantime.
    func clearIfUnchanged() {
        if pendingChangeCount == pasteboard.changeCount { pasteboard.clearContents() }
        pendingChangeCount = nil
    }

    public func readImageFromClipboard() -> NSImage? {
        guard let image = NSImage(pasteboard: pasteboard), image.isValid else { return nil }
        return image
    }

    public func readStringFromClipboard() -> String? {
        pasteboard.string(forType: .string)
    }
}
