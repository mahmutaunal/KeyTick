//
//  ScreenQRReader.swift
//  KeyTick
//
//  Finds QR codes that are visible on any display. Screenshots stay in memory.
//  AlpWare Studio — © 2026
//

import CoreGraphics
import KeyTickCore
import ScreenCaptureKit

enum ScreenQRReader {
    enum ReadError: Error {
        case permissionNeeded
    }

    static func read() async throws -> [String] {
        guard CGPreflightScreenCaptureAccess() else {
            // Shows the system prompt the first time only.
            CGRequestScreenCaptureAccess()
            throw ReadError.permissionNeeded
        }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        // KeyTick's own windows may show export codes; they are never the target.
        let ownApp = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }

        var payloads: [String] = []
        for display in content.displays {
            let filter = SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: [])
            let configuration = SCStreamConfiguration()
            configuration.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
            configuration.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
            configuration.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
            payloads += QRCodeScanner.detectQRCodes(in: image).filter { !payloads.contains($0) }
        }
        return payloads
    }
}
