import AVFoundation
import SwiftUI
import UIKit

/// Mirrored front-camera preview via `AVCaptureVideoPreviewLayer`.
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    var captureDevice: AVCaptureDevice?
    var camera: CameraManager?
    var mirrored: Bool = true
    var onHorizonCaptureRotation: ((CGFloat) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, CameraRotationAngleProviding {
        weak var previewView: CameraPreviewUIView?

        func horizonLevelCaptureRotationAngle() -> CGFloat {
            previewView?.horizonLevelCaptureRotationAngle()
                ?? BoothInterfaceOrientation.fallbackCaptureAngle()
        }
    }

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        context.coordinator.previewView = view
        camera?.rotationAngleProvider = context.coordinator
        view.onHorizonCaptureRotation = onHorizonCaptureRotation
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        if let captureDevice {
            view.bindRotationCoordinator(device: captureDevice)
        }
        return view
    }

    func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {
        context.coordinator.previewView = uiView
        camera?.rotationAngleProvider = context.coordinator
        uiView.onHorizonCaptureRotation = onHorizonCaptureRotation
        uiView.previewLayer.session = session
        if let captureDevice {
            uiView.bindRotationCoordinator(device: captureDevice)
        }
        uiView.syncPreviewRotationFromCoordinator()
    }
}

final class CameraPreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    private var rotationCoordinator: Any?
    private var coordinatorCacheKey: String?
    private var orientationObserver: NSObjectProtocol?
    private weak var associatedDevice: AVCaptureDevice?
    var onHorizonCaptureRotation: ((CGFloat) -> Void)?

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        orientationObserver = NotificationCenter.default.addObserver(
            forName: .boothInterfaceOrientationDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.forceRebuildRotationCoordinator()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let orientationObserver {
            NotificationCenter.default.removeObserver(orientationObserver)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        syncPreviewRotationFromCoordinator()
    }

    func bindRotationCoordinator(device: AVCaptureDevice) {
        associatedDevice = device
        rebuildRotationCoordinatorIfNeeded()
    }

    func forceRebuildRotationCoordinator() {
        coordinatorCacheKey = nil
        rebuildRotationCoordinatorIfNeeded()
    }

    private func rebuildRotationCoordinatorIfNeeded() {
        guard let device = associatedDevice else { return }
        let key = "\(device.uniqueID)-\(BoothInterfaceOrientation.currentLabel())"
        if key == coordinatorCacheKey {
            syncPreviewRotationFromCoordinator()
            return
        }
        coordinatorCacheKey = key
        if #available(iOS 17.0, *) {
            rotationCoordinator = AVCaptureDevice.RotationCoordinator(
                device: device,
                previewLayer: previewLayer
            )
        } else {
            rotationCoordinator = nil
        }
        syncPreviewRotationFromCoordinator()
    }

    func syncPreviewRotationFromCoordinator() {
        guard #available(iOS 17.0, *),
              let coordinator = rotationCoordinator as? AVCaptureDevice.RotationCoordinator,
              let conn = previewLayer.connection else {
            applyFallbackPreviewRotation()
            return
        }

        let previewAngle = coordinator.videoRotationAngleForHorizonLevelPreview
        let captureAngle = coordinator.videoRotationAngleForHorizonLevelCapture
        if conn.isVideoRotationAngleSupported(previewAngle) {
            conn.videoRotationAngle = previewAngle
        }
        conn.automaticallyAdjustsVideoMirroring = false
        conn.isVideoMirrored = true

        onHorizonCaptureRotation?(captureAngle)
    }

    private func applyFallbackPreviewRotation() {
        guard let conn = previewLayer.connection else { return }
        let angle = BoothInterfaceOrientation.fallbackCaptureAngle()
        if conn.isVideoRotationAngleSupported(angle) {
            conn.videoRotationAngle = angle
        }
        conn.automaticallyAdjustsVideoMirroring = false
        conn.isVideoMirrored = true
        onHorizonCaptureRotation?(angle)
    }

    func horizonLevelCaptureRotationAngle() -> CGFloat {
        if #available(iOS 17.0, *),
           let coordinator = rotationCoordinator as? AVCaptureDevice.RotationCoordinator {
            return coordinator.videoRotationAngleForHorizonLevelCapture
        }
        return BoothInterfaceOrientation.fallbackCaptureAngle()
    }
}