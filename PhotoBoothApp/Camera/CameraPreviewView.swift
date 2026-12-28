import AVFoundation
import SwiftUI
import UIKit

/// Mirrored front-camera preview via `AVCaptureVideoPreviewLayer`.
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    var captureDevice: AVCaptureDevice?
    var mirrored: Bool = true

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        if mirrored {
            view.previewLayer.connection?.automaticallyAdjustsVideoMirroring = false
            view.previewLayer.connection?.isVideoMirrored = true
        }
        if let captureDevice {
            view.bindRotationCoordinator(device: captureDevice)
        }
        return view
    }

    func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {
        uiView.previewLayer.session = session
        if let captureDevice {
            uiView.bindRotationCoordinator(device: captureDevice)
        }
    }
}

final class CameraPreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    private var rotationCoordinator: Any?
    private var rotationDeviceID: String?

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    func bindRotationCoordinator(device: AVCaptureDevice) {
        guard rotationDeviceID != device.uniqueID else { return }
        rotationDeviceID = device.uniqueID
        if #available(iOS 17.0, *) {
            rotationCoordinator = AVCaptureDevice.RotationCoordinator(
                device: device,
                previewLayer: previewLayer
            )
        } else {
            rotationCoordinator = nil
        }
    }
}