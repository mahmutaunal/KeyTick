//
//  QRCodeGenerator.swift
//  KeyTick
//
//  AlpWare Studio — © 2026
//

import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

public enum QRCodeGenerator {
    /// Renders a crisp QR code with the quiet zone scanners need around it.
    public static func makeImage(for text: String, moduleSize: Int = 8) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        // Dense migration payloads are easier to scan with fewer, larger modules.
        filter.correctionLevel = "L"
        guard let output = filter.outputImage else { return nil }

        let quietZone: CGFloat = 4
        let canvas = output.extent.insetBy(dx: -quietZone, dy: -quietZone)
        let scale = CGAffineTransform(scaleX: CGFloat(moduleSize), y: CGFloat(moduleSize))
        let image = output
            .composited(over: CIImage(color: .white).cropped(to: canvas))
            .samplingNearest()
            .transformed(by: scale)
        return CIContext().createCGImage(image, from: image.extent)
    }
}
