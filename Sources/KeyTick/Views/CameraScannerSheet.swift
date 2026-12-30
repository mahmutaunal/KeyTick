//
//  CameraScannerSheet.swift
//  KeyTick
//
//  AlpWare Studio — © 2026
//

import AppKit
import AVFoundation
import KeyTickCore
import SwiftUI

struct CameraScannerSheet: View {
    /// Called with every scanned payload when the user (or a completed export) finishes.
    let onFinish: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = CameraScannerModel()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scan QR with Camera")
                        .font(.title3.weight(.bold))
                    Text("Google Authenticator: Menu → Transfer accounts → Export accounts")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if model.cameras.count > 1 {
                    Picker("Camera", selection: $model.selectedCameraID) {
                        ForEach(model.cameras) { camera in
                            Text(camera.name).tag(Optional(camera.id))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }

            viewport
                .frame(width: 520, height: 330)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            footer
        }
        .padding(20)
        .frame(width: 560)
        .task { await model.start() }
        .onDisappear { model.stop() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasConnectedNotification)) { _ in
            model.refreshCameras()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasDisconnectedNotification)) { _ in
            model.refreshCameras()
        }
        .task(id: model.scan.isGoogleExportComplete) {
            guard model.scan.isGoogleExportComplete else { return }
            // Leave the success state visible for a moment before moving on.
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    @ViewBuilder
    private var viewport: some View {
        switch model.state {
        case .starting, .running:
            ZStack {
                Color.black
                CameraPreview(session: model.pipeline.session)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        model.isFlashing ? Color.green : Color.white.opacity(0.85),
                        style: StrokeStyle(lineWidth: model.isFlashing ? 5 : 2.5, dash: model.isFlashing ? [] : [34, 14])
                    )
                    .frame(width: 270, height: 270)
                    .animation(.easeOut(duration: 0.18), value: model.isFlashing)
                if model.isFlashing {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.white, .green)
                        .transition(.scale.combined(with: .opacity))
                }
                if model.state == .starting {
                    ProgressView().controlSize(.large).tint(.white)
                }
            }
        case .denied:
            message(
                icon: "video.slash.fill",
                title: String(localized: "Camera access is off"),
                text: String(localized: "Allow KeyTick in System Settings → Privacy & Security → Camera, then reopen this window.")
            ) {
                Button("Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .liquidGlassButton(prominent: true)
            }
        case .noCamera:
            message(
                icon: "web.camera",
                title: String(localized: "No camera found"),
                text: String(localized: "Connect a camera. Scanning starts by itself once it is connected.")
            ) { EmptyView() }
        case .failed(let reason):
            message(icon: "exclamationmark.triangle.fill", title: String(localized: "Could not open the camera"), text: reason) { EmptyView() }
        }
    }

    private func message<Action: View>(
        icon: String,
        title: String,
        text: String,
        @ViewBuilder action: () -> Action
    ) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            action()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.primary.opacity(0.06))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(model.scan.payloads.isEmpty ? Color.primary : Color.green)
                Text(model.hint ?? defaultHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Button("Cancel") { dismiss() }
                .liquidGlassButton()
                .keyboardShortcut(.cancelAction)
            Button("Done") { finish() }
                .liquidGlassButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(model.scan.payloads.isEmpty)
        }
    }

    private var statusTitle: String {
        let scan = model.scan
        if scan.payloads.isEmpty { return String(localized: "Hold the QR code inside the frame") }
        if scan.totalParts > 1 {
            return String(localized: "\(scan.scannedParts)/\(scan.totalParts) codes scanned · \(accountCountText(scan.accountCount))")
        }
        return String(localized: "\(accountCountText(scan.accountCount)) scanned")
    }

    private var defaultHint: String {
        let scan = model.scan
        if scan.isGoogleExportComplete { return String(localized: "Done, preparing accounts…") }
        if scan.totalParts > scan.scannedParts { return String(localized: "Tap “Next” on the phone and show the next code.") }
        if !scan.payloads.isEmpty { return String(localized: "Show more codes if you have any, or press Done.") }
        return String(localized: "Not scanning? Move the phone back a little and lower its brightness.")
    }

    private func finish() {
        let payloads = model.scan.payloads
        model.stop()
        dismiss()
        onFinish(payloads)
    }
}
