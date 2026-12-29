#!/usr/bin/env swift
//
//  generate-icon.swift
//  KeyTick
//
//  Generates a Liquid Glass macOS squircle KeyTick.icns app icon using CoreGraphics/AppKit.
//  AlpWare Studio — © 2026
//

import AppKit
import CoreGraphics
import Foundation

func renderIcon(size: Int) -> NSImage {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * 0.085
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = rect.width * 0.228
    let squircle = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Soft layered drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.022), blur: s * 0.048, color: CGColor(gray: 0, alpha: 0.36))
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.05, green: 0.09, blue: 0.17, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Base deep sapphire-to-electric-indigo glass backdrop
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.04, green: 0.08, blue: 0.18, alpha: 1.0),
        CGColor(red: 0.09, green: 0.19, blue: 0.42, alpha: 1.0),
        CGColor(red: 0.16, green: 0.36, blue: 0.68, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.minX, y: rect.minY),
            end: CGPoint(x: rect.maxX, y: rect.maxY),
            options: []
        )
    }

    // Upper-left cyan caustic glow
    let cyanGlow = [
        CGColor(red: 0.28, green: 0.84, blue: 1.0, alpha: 0.48),
        CGColor(red: 0.28, green: 0.84, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: cyanGlow, locations: [0.0, 1.0]) {
        let c = CGPoint(x: s * 0.28, y: s * 0.78)
        ctx.drawRadialGradient(glow, startCenter: c, startRadius: 0, endCenter: c, endRadius: s * 0.52, options: [])
    }

    // Lower-right violet refraction bounce
    let violetGlow = [
        CGColor(red: 0.54, green: 0.36, blue: 1.0, alpha: 0.42),
        CGColor(red: 0.54, green: 0.36, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: violetGlow, locations: [0.0, 1.0]) {
        let c = CGPoint(x: s * 0.76, y: s * 0.24)
        ctx.drawRadialGradient(glow, startCenter: c, startRadius: 0, endCenter: c, endRadius: s * 0.50, options: [])
    }

    // Diagonal Liquid Glass sheen sweep across upper half
    let sheenColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.04),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let sheen = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawLinearGradient(
            sheen,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX * 0.78, y: rect.midY * 0.9),
            options: []
        )
    }

    // Outer specular glass rim highlight
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.34))
    ctx.setLineWidth(max(1.2, s * 0.016))
    ctx.strokePath()
    ctx.restoreGState()

    // Central frosted Liquid Glass disc (refraction lens behind ring & key)
    let center = CGPoint(x: s * 0.5, y: s * 0.5)
    let lensRadius = s * 0.315
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.032, color: CGColor(red: 0.0, green: 0.04, blue: 0.14, alpha: 0.45))
    ctx.addEllipse(in: CGRect(x: center.x - lensRadius, y: center.y - lensRadius, width: lensRadius * 2, height: lensRadius * 2))
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.12))
    ctx.fillPath()
    ctx.restoreGState()

    // Lens specular rim
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: center.x - lensRadius, y: center.y - lensRadius, width: lensRadius * 2, height: lensRadius * 2))
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.38))
    ctx.setLineWidth(max(1.0, s * 0.010))
    ctx.strokePath()
    ctx.restoreGState()

    // Countdown track ring
    let ringRadius = s * 0.245
    let ringWidth = s * 0.050

    ctx.saveGState()
    ctx.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.18))
    ctx.setLineWidth(ringWidth)
    ctx.strokePath()

    // Luminous cyan-to-azure countdown arc (~74%)
    let startAngle = CGFloat.pi / 2
    let endAngle = startAngle - CGFloat.pi * 2 * 0.74
    ctx.setShadow(offset: .zero, blur: s * 0.032, color: CGColor(red: 0.30, green: 0.88, blue: 1.0, alpha: 0.78))
    ctx.addArc(center: center, radius: ringRadius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
    ctx.setLineCap(.round)
    ctx.setStrokeColor(CGColor(red: 0.42, green: 0.90, blue: 1.0, alpha: 1.0))
    ctx.setLineWidth(ringWidth)
    ctx.strokePath()
    ctx.restoreGState()

    // Crisp elevated key emblem centered inside the lens
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.010), blur: s * 0.018, color: CGColor(red: 0.0, green: 0.08, blue: 0.22, alpha: 0.42))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(CGColor(red: 0.98, green: 0.99, blue: 1.0, alpha: 1.0))
    ctx.setFillColor(CGColor(red: 0.98, green: 0.99, blue: 1.0, alpha: 1.0))

    let keyHeadCenter = CGPoint(x: s * 0.432, y: s * 0.5)
    let keyHeadRadius = s * 0.072
    let keyStroke = s * 0.042

    ctx.addArc(center: keyHeadCenter, radius: keyHeadRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.setLineWidth(keyStroke)
    ctx.strokePath()

    ctx.move(to: CGPoint(x: keyHeadCenter.x + keyHeadRadius, y: center.y))
    ctx.addLine(to: CGPoint(x: s * 0.625, y: center.y))
    ctx.setLineWidth(keyStroke)
    ctx.strokePath()

    ctx.move(to: CGPoint(x: s * 0.573, y: center.y))
    ctx.addLine(to: CGPoint(x: s * 0.573, y: center.y - s * 0.056))
    ctx.move(to: CGPoint(x: s * 0.622, y: center.y))
    ctx.addLine(to: CGPoint(x: s * 0.622, y: center.y - s * 0.040))
    ctx.setLineWidth(keyStroke * 0.88)
    ctx.strokePath()

    // Glowing tick pearl at top of ring
    let dotCenter = CGPoint(x: center.x, y: center.y + ringRadius)
    let dotRadius = ringWidth * 0.56
    ctx.addEllipse(in: CGRect(x: dotCenter.x - dotRadius, y: dotCenter.y - dotRadius, width: dotRadius * 2, height: dotRadius * 2))
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    image.unlockFocus()
    return image
}

func savePNG(_ image: NSImage, to url: URL, pixelSize: Int) throws {
    guard let scaled = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: scaled)
    image.draw(in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    NSGraphicsContext.restoreGraphicsState()

    guard let png = scaled.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 3)
    }
    try png.write(to: url)
}

let outputDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources"
let fileManager = FileManager.default
let iconsetURL = URL(fileURLWithPath: outputDir).appendingPathComponent("KeyTick.iconset")
let icnsURL = URL(fileURLWithPath: outputDir).appendingPathComponent("KeyTick.icns")

try? fileManager.removeItem(at: iconsetURL)
try fileManager.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

let specs: [(name: String, size: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

let masterImage = renderIcon(size: 1024)
for spec in specs {
    try savePNG(masterImage, to: iconsetURL.appendingPathComponent(spec.name), pixelSize: spec.size)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()

try? fileManager.removeItem(at: iconsetURL)

if process.terminationStatus == 0 {
    print("Generated Liquid Glass icon: \(icnsURL.path)")
} else {
    fputs("iconutil failed with status \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}
