//
//  MenuBarIcon.swift
//  KeyTick
//
//  Menu bar glyphs. The default is a "2FA" badge in the style of the macOS
//  input-source badge, so the item says what it is at a glance.
//  AlpWare Studio — © 2026
//

import AppKit
import KeyTickCore
import SwiftUI

struct MenuBarIcon: View {
    let style: MenuBarIconStyle

    var body: some View {
        switch style {
        case .badge: Image(nsImage: Self.badge)
        case .shield: Image(systemName: "lock.shield.fill")
        case .key: Image(systemName: "key.fill")
        }
    }

    private static let badge: NSImage = {
        let size = NSSize(width: 26, height: 16)
        let image = NSImage(size: size)
        for scale in [1, 2, 3] {
            guard let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(size.width) * scale,
                pixelsHigh: Int(size.height) * scale,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ) else { continue }
            rep.size = size

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 4, yRadius: 4).fill()

            // Punch the text out of the badge so the menu bar shows through.
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            let text = NSAttributedString(string: "2FA", attributes: [
                .font: NSFont.systemFont(ofSize: 10.5, weight: .heavy),
                .foregroundColor: NSColor.black
            ])
            let textSize = text.size()
            text.draw(at: NSPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2))
            NSGraphicsContext.restoreGraphicsState()
            image.addRepresentation(rep)
        }
        image.isTemplate = true
        return image
    }()
}
