import AVFoundation
import Foundation
import UIKit

enum CameraManagerError: LocalizedError {
    case permissionDenied
    case noFrontCamera
    case configurationFailed
    case captureFailed
    case notRunning

    var errorDescription: String? {
        switch self {
        case .permissionDenied: return "Camera access is required for the photo booth."
        case .noFrontCamera: return "No front camera available."
        case .configurationFailed: return "Could not configure the camera."
        case .captureFailed: return "Photo capture failed."
        case .notRunning: return "Camera is not running."
        }
    }
}

/// Single `AVCaptureSession` with front camera, mirrored preview, and per-shot AE/AF/AWB lock.
@Observable
@MainActor
final class CameraManager: NSObject {
    private(set) var isRunning = false
    private(set) var authorizationStatus: AVAuthorizationStatus = .notDetermined

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let videoQueue = DispatchQueue(label: "com.vivitok.camera.video", qos: .userInitiated)
    private var captureDevice: AVCaptureDevice?

    /// Called on `videoQueue` with each preview frame (for Vision).
    nonisolated(unsafe) var onVideoSampleBuffer: (@Sendable (CMSampleBuffer) -> Void)?

    /// Device bound to the active session (for preview rotation coordinator).
    var previewDevice: AVCaptureDevice? { captureDevice }
    private var photoContinuation: CheckedContinuation<UIImage, Error>?

    override init() {
        super.init()
        authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    }

    func requestAccessIfNeeded() async -> Bool {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        authorizationStatus = status
        switch status {
        case .authorized:
            return true
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            authorizationStatus = granted ? .authorized : .denied
            return granted
        default:
            return false
        }
    }

    func startSession() async {
        guard await requestAccessIfNeeded() else { return }
        guard !isRunning else { return }

        session.beginConfiguration()
        session.sessionPreset = .photo

        for input in session.inputs {
            session.removeInput(input)
        }
        for output in session.outputs {
            session.removeOutput(output)
        }

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            session.commitConfiguration()
            return
        }
        captureDevice = device

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                throw CameraManagerError.configurationFailed
            }
            session.addInput(input)
        } catch {
            session.commitConfiguration()
            return
        }

        guard session.canAddOutput(photoOutput) else {
            session.commitConfiguration()
            return
        }
        session.addOutput(photoOutput)
        if #available(iOS 17.0, *) {
            if let maxDim = device.activeFormat.supportedMaxPhotoDimensions.last {
                photoOutput.maxPhotoDimensions = maxDim
            }
        } else {
            photoOutput.isHighResolutionCaptureEnabled = true
        }

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }
        if let connection = videoOutput.connection(with: .video) {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }

        session.commitConfiguration()

        let captureSession = session
        await Task.detached {
            captureSession.startRunning()
        }.value
        isRunning = true
    }

    func stopSession() async {
        guard isRunning else { return }
        onVideoSampleBuffer = nil
        let captureSession = session
        await Task.detached {
            captureSession.stopRunning()
        }.value
        isRunning = false
    }

    func lockExposureFocusWhiteBalance() async throws {
        guard let device = captureDevice else { throw CameraManagerError.configurationFailed }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        if device.isFocusModeSupported(.autoFocus) {
            device.focusMode = .autoFocus
        }
        if device.isExposureModeSupported(.autoExpose) {
            device.exposureMode = .autoExpose
        }
        if device.isWhiteBalanceModeSupported(.autoWhiteBalance) {
            device.whiteBalanceMode = .autoWhiteBalance
        }

        try await Task.sleep(for: .milliseconds(350))

        if device.isFocusModeSupported(.locked) {
            device.focusMode = .locked
        }
        if device.isExposureModeSupported(.locked) {
            device.exposureMode = .locked
        }
        if device.isWhiteBalanceModeSupported(.locked) {
            device.whiteBalanceMode = .locked
        }
    }

    func capturePhoto() async throws -> UIImage {
        guard isRunning else { throw CameraManagerError.notRunning }

        return try await withCheckedThrowingContinuation { continuation in
            photoContinuation = continuation
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            if #available(iOS 17.0, *) {
                settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
            } else {
                settings.isHighResolutionPhotoEnabled = true
            }
            photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }
}

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let handler = onVideoSampleBuffer else { return }
        handler(sampleBuffer)
    }
}

extension CameraManager: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        Task { @MainActor in
            if let error {
                photoContinuation?.resume(throwing: error)
                photoContinuation = nil
                return
            }
            guard let data = photo.fileDataRepresentation(),
                  var image = UIImage(data: data) else {
                photoContinuation?.resume(throwing: CameraManagerError.captureFailed)
                photoContinuation = nil
                return
            }
            image = image.normalizedOrientation()
            image = image.mirroredLikePreview()
            photoContinuation?.resume(returning: image)
            photoContinuation = nil
        }
    }
}

private extension UIImage {
    func normalizedOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Match horizontally mirrored live preview (requirements §2 live mirror preview).
    func mirroredLikePreview() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            ctx.cgContext.translateBy(x: size.width, y: 0)
            ctx.cgContext.scaleBy(x: -1, y: 1)
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}