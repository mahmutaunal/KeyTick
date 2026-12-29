//
//  ClipboardService.swift
//  KeyTick
//
//  Secure clipboard helper supporting ConcealedType flag and safe auto-clear.
//  AlpWare Studio — © 2026
//

import AppKit
import Foundation

@MainActor
public final class ClipboardService {
    private var clearWorkItem: DispatchWorkItem?
    private static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    public init() {}

    public func copySensitive(_ value: String, autoClearAfter seconds: TimeInterval? = 30, markConcealed: Bool = true) {
        clearWorkItem?.cancel()
        clearWorkItem = nil

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)

        if markConcealed {
            // Signals clipboard history managers (Maccy, Raycast, 1Password, etc.) not to archive OTP codes.
            pasteboard.setData(Data(), forType: Self.concealedType)
            pasteboard.setData(Data(), forType: Self.transientType)
        }

        let capturedChangeCount = pasteboard.changeCount

        if let seconds, seconds > 0 {
            let workItem = DispatchWorkItem { [weak self] in
                Task { @MainActor in
                    let current = NSPasteboard.general
                    if current.changeCount == capturedChangeCount {
                        current.clearContents()
                    }
                    self?.clearWorkItem = nil
                }
            }
            clearWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: workItem)
        }
    }

    public func readImageFromClipboard() -> NSImage? {
        let pasteboard = NSPasteboard.general
        if let image = NSImage(pasteboard: pasteboard), image.isValid {
            return image
        }
        return nil
    }

    public func readStringFromClipboard() -> String? {
        NSPasteboard.general.string(forType: .string)
    }
}
