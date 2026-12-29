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
                    Text("Kamerayla QR Tara")
                        .font(.title3.weight(.bold))
                    Text("Google Authenticator: Menü → Hesapları aktar → Hesapları dışa aktar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if model.cameras.count > 1 {
                    Picker("Kamera", selection: $model.selectedCameraID) {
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
                title: "Kamera izni kapalı",
                text: "Sistem Ayarları → Gizlilik ve Güvenlik → Kamera bölümünden KeyTick'e izin verin, ardından bu pencereyi yeniden açın."
            ) {
                Button("Sistem Ayarlarını Aç") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .liquidGlassButton(prominent: true)
            }
        case .noCamera:
            message(
                icon: "web.camera",
                title: "Kamera bulunamadı",
                text: "Bir kamera bağlayın; bağlandığında tarama kendiliğinden başlar."
            ) { EmptyView() }
        case .failed(let reason):
            message(icon: "exclamationmark.triangle.fill", title: "Kamera açılamadı", text: reason) { EmptyView() }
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
            Button("Vazgeç") { dismiss() }
                .liquidGlassButton()
                .keyboardShortcut(.cancelAction)
            Button("Bitti") { finish() }
                .liquidGlassButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(model.scan.payloads.isEmpty)
        }
    }

    private var statusTitle: String {
        let scan = model.scan
        if scan.payloads.isEmpty { return "QR kodu çerçeveye gösterin" }
        if scan.totalParts > 1 {
            return "\(scan.scannedParts)/\(scan.totalParts) kod okundu · \(scan.accountCount) hesap"
        }
        return "\(scan.accountCount) hesap okundu"
    }

    private var defaultHint: String {
        let scan = model.scan
        if scan.isGoogleExportComplete { return "Tamamlandı, hesaplar hazırlanıyor…" }
        if scan.totalParts > scan.scannedParts { return "Telefonda “İleri”ye dokunup sıradaki kodu gösterin." }
        if !scan.payloads.isEmpty { return "Başka kod varsa göstermeye devam edin veya Bitti'ye basın." }
        return "Okumuyorsa telefonu biraz uzaklaştırın ve ekran parlaklığını düşürün."
    }

    private func finish() {
        let payloads = model.scan.payloads
        model.stop()
        dismiss()
        onFinish(payloads)
    }
}
