//
//  QRCodeScanner.swift
//  KeyTick
//
//  Local offline QR code detection using Apple Vision (with CoreImage fallback).
//  Supports multiple QR codes per image, batch image files, PDF pages, and NSImage.
//  AlpWare Studio — © 2026
//

import AppKit
import CoreImage
import Foundation
import ImageIO
import PDFKit
import Vision

public enum QRCodeScannerError: LocalizedError, Sendable {
    case unreadableImage(String)
    case noQRCodesFound

    public var errorDescription: String? {
        switch self {
        case .unreadableImage(let name):
            return "\(name) görseli okunamadı."
        case .noQRCodesFound:
            return "Seçilen görsellerde QR kod bulunamadı."
        }
    }
}

public struct QRScanOutcome: Sendable {
    public let payloads: [String]
    public let warnings: [String]
}

public enum QRCodeScanner {
    public static func scanFiles(at urls: [URL]) -> QRScanOutcome {
        var payloads: [String] = []
        var warnings: [String] = []

        for url in urls {
            let ext = url.pathExtension.lowercased()
            if ext == "pdf" {
                let pdfResult = scanPDF(at: url)
                payloads.append(contentsOf: pdfResult.payloads)
                warnings.append(contentsOf: pdfResult.warnings)
                continue
            }

            guard let cgImage = loadCGImage(from: url) else {
                warnings.append("\(url.lastPathComponent) görseli okunamadı.")
                continue
            }

            let found = detectQRCodes(in: cgImage)
            if found.isEmpty {
                warnings.append("\(url.lastPathComponent) içinde QR kod bulunamadı.")
            } else {
                payloads.append(contentsOf: found)
            }
        }

        return QRScanOutcome(payloads: payloads, warnings: warnings)
    }

    public static func scanImage(_ image: NSImage) -> [String] {
        var proposedRect = CGRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return []
        }
        return detectQRCodes(in: cgImage)
    }

    public static func detectQRCodes(in cgImage: CGImage) -> [String] {
        var results = detectWithVision(in: cgImage)
        if results.isEmpty {
            results = detectWithCoreImage(in: cgImage)
        }
        // Preserve order while removing exact duplicates from the same frame.
        var seen = Set<String>()
        return results.filter { seen.insert($0).inserted }
    }

    /// Live camera frames: Vision only, called several times per second.
    public static func detectQRCodes(in pixelBuffer: CVPixelBuffer) -> [String] {
        detectWithVision(using: VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:]))
    }

    private static func detectWithVision(in cgImage: CGImage) -> [String] {
        detectWithVision(using: VNImageRequestHandler(cgImage: cgImage, options: [:]))
    }

    private static func detectWithVision(using handler: VNImageRequestHandler) -> [String] {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]

        do {
            try handler.perform([request])
        } catch {
            return []
        }

        guard let observations = request.results else { return [] }
        return observations.compactMap { $0.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func detectWithCoreImage(in cgImage: CGImage) -> [String] {
        let context = CIContext()
        guard let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: context,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        ) else {
            return []
        }

        let ciImage = CIImage(cgImage: cgImage)
        let features = detector.features(in: ciImage)
        return features.compactMap { ($0 as? CIQRCodeFeature)?.messageString?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func scanPDF(at url: URL) -> QRScanOutcome {
        guard let document = PDFDocument(url: url) else {
            return QRScanOutcome(payloads: [], warnings: ["\(url.lastPathComponent) PDF dosyası açılamadı."])
        }

        var payloads: [String] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let scale: CGFloat = 2.0
            let size = NSSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
            let image = page.thumbnail(of: size, for: .mediaBox)
            payloads.append(contentsOf: scanImage(image))
        }

        let warnings = payloads.isEmpty ? ["\(url.lastPathComponent) içinde QR kod bulunamadı."] : []
        return QRScanOutcome(payloads: payloads, warnings: warnings)
    }

    private static func loadCGImage(from url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
