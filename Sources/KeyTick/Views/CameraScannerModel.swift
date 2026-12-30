//
//  CameraScannerModel.swift
//  KeyTick
//
//  Live, fully offline QR scanning with the Mac's camera. Frames are analyzed in
//  memory by Apple Vision and never stored.
//  AlpWare Studio — © 2026
//

import AppKit
@preconcurrency import AVFoundation
import KeyTickCore
import SwiftUI
import Vision

@MainActor
final class CameraScannerModel: ObservableObject {
    enum State: Equatable {
        case starting
        case running
        case denied
        case noCamera
        case failed(String)
    }

    struct Camera: Identifiable, Equatable {
        let id: String
        let name: String
    }

    @Published private(set) var state: State = .starting
    @Published private(set) var scan = QRScanSession()
    @Published private(set) var cameras: [Camera] = []
    @Published private(set) var hint: String?
    /// Flips on each accepted code to drive the green flash.
    @Published private(set) var isFlashing = false
    @Published var selectedCameraID: String? {
        didSet {
            guard isActive, let selectedCameraID, selectedCameraID != oldValue else { return }
            state = .starting
            pipeline.start(deviceID: selectedCameraID)
        }
    }

    let pipeline = CapturePipeline()
    private var isActive = false
    private var flashTask: Task<Void, Never>?

    func start() async {
        guard !isActive else { return }
        isActive = true

        pipeline.onPayloads = { [weak self] payloads in
            Task { @MainActor in self?.handle(payloads) }
        }
        pipeline.onStateChange = { [weak self] error in
            Task { @MainActor in
                guard let self, self.isActive else { return }
                self.state = error.map(State.failed) ?? .running
            }
        }

        guard await AVCaptureDevice.requestAccess(for: .video) else {
            state = .denied
            return
        }
        // The sheet may have been closed while the permission prompt was open.
        guard isActive else { return }
        refreshCameras()
    }

    func stop() {
        isActive = false
        flashTask?.cancel()
        pipeline.stop()
    }

    func refreshCameras() {
        guard isActive, state != .denied else { return }
        // Built-in first: with Continuity Camera the default may be the very phone
        // whose screen is supposed to be scanned.
        let devices = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video,
            position: .unspecified
        ).devices
        cameras = devices.map { Camera(id: $0.uniqueID, name: $0.localizedName) }

        if cameras.isEmpty {
            selectedCameraID = nil
            pipeline.stop()
            state = .noCamera
        } else if !cameras.contains(where: { $0.id == selectedCameraID }) {
            selectedCameraID = cameras[0].id
        }
    }

    private func handle(_ payloads: [String]) {
        guard isActive else { return }
        for payload in payloads {
            switch scan.ingest(payload) {
            case .added:
                hint = nil
                flash()
            case .unsupported:
                hint = String(localized: "This QR code is not a 2FA code.")
            case .alreadyScanned:
                if scan.totalParts > scan.scannedParts {
                    hint = String(localized: "Already scanned. Tap “Next” on the phone and show the next code.")
                }
            }
        }
    }

    private func flash() {
        NSSound(named: "Glass")?.play()
        isFlashing = true
        flashTask?.cancel()
        flashTask = Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            isFlashing = false
        }
    }
}

/// Owns the capture session. All mutable state is confined to `queue`; the two
/// callbacks are assigned once, before `start`.
final class CapturePipeline: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    var onPayloads: (@Sendable ([String]) -> Void)?
    var onStateChange: (@Sendable (_ error: String?) -> Void)?

    private let queue = DispatchQueue(label: "com.alpwarestudio.KeyTick.camera", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()
    private var lastAnalysis = Date.distantPast
    private var runtimeErrorObserver: NSObjectProtocol?

    override init() {
        super.init()
        runtimeErrorObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification,
            object: session,
            queue: nil
        ) { [weak self] note in
            let error = note.userInfo?[AVCaptureSessionErrorKey] as? NSError
            self?.onStateChange?(error?.localizedDescription ?? String(localized: "The camera stopped."))
        }
    }

    deinit {
        if let runtimeErrorObserver {
            NotificationCenter.default.removeObserver(runtimeErrorObserver)
        }
    }

    func start(deviceID: String) {
        queue.async { [self] in
            do {
                try configure(deviceID: deviceID)
                if !session.isRunning { session.startRunning() }
                onStateChange?(session.isRunning ? nil : String(localized: "The camera could not be started."))
            } catch {
                onStateChange?(error.localizedDescription)
            }
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configure(deviceID: String) throws {
        guard let device = AVCaptureDevice(uniqueID: deviceID) else {
            throw CocoaError(.featureUnsupported)
        }
        let input = try AVCaptureDeviceInput(device: device)

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.inputs.forEach(session.removeInput)
        // Google packs 10 accounts into one dense code, so resolution matters.
        session.sessionPreset = .high
        guard session.canAddInput(input) else { throw CocoaError(.featureUnsupported) }
        session.addInput(input)
        if session.canSetSessionPreset(.hd1920x1080) {
            session.sessionPreset = .hd1920x1080
        }

        if session.outputs.isEmpty, session.canAddOutput(output) {
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            session.addOutput(output)
        }

        if device.isFocusModeSupported(.continuousAutoFocus), (try? device.lockForConfiguration()) != nil {
            device.focusMode = .continuousAutoFocus
            device.unlockForConfiguration()
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // Around 8 analyses per second is instant for the user and easy on the CPU.
        let now = Date()
        guard now.timeIntervalSince(lastAnalysis) > 0.12,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastAnalysis = now

        let payloads = QRCodeScanner.detectQRCodes(in: pixelBuffer)
        if !payloads.isEmpty { onPayloads?(payloads) }
    }
}

struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> PreviewView { PreviewView(session: session) }
    func updateNSView(_ nsView: PreviewView, context: Context) { nsView.mirror() }

    final class PreviewView: NSView {
        private let preview: AVCaptureVideoPreviewLayer

        init(session: AVCaptureSession) {
            preview = AVCaptureVideoPreviewLayer(session: session)
            super.init(frame: .zero)
            wantsLayer = true
            preview.videoGravity = .resizeAspectFill
            layer?.addSublayer(preview)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            preview.frame = bounds
            CATransaction.commit()
            mirror()
        }

        /// A mirrored picture makes it natural to steer the phone into the frame.
        /// Detection uses the unmirrored buffers, so it is unaffected.
        func mirror() {
            guard let connection = preview.connection, connection.isVideoMirroringSupported else { return }
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
    }
}
