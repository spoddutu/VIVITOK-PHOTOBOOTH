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
    /// Set when `startSession()` fails (shown in booth alert).
    private(set) var lastStartDiagnostic: String?
    /// True when Simulator has no capture device; synthetic preview + snapshot used for QA.
    private(set) var usesSimulatorFallback = false

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    private var movieOutputAttached = false
    private let videoOutput = AVCaptureVideoDataOutput()
    private let videoQueue = DispatchQueue(label: "com.vivitok.camera.video", qos: .userInitiated)
    private var captureDevice: AVCaptureDevice?

    /// Called on `videoQueue` with each preview frame (for Vision).
    nonisolated(unsafe) var onVideoSampleBuffer: (@Sendable (CMSampleBuffer) -> Void)?

    /// Device bound to the active session (for preview rotation coordinator).
    var previewDevice: AVCaptureDevice? { captureDevice }
    /// Synced from live preview `RotationCoordinator` (correct horizon capture vs preview).
    private(set) var horizonCaptureRotationAngle: CGFloat = 90
    weak var rotationAngleProvider: (any CameraRotationAngleProviding)?
    private var photoContinuation: CheckedContinuation<UIImage, Error>?
    private var movieContinuation: CheckedContinuation<URL, Error>?
    private var activeMovieURL: URL?

    func updateHorizonCaptureRotation(angle: CGFloat) {
        horizonCaptureRotationAngle = angle
        syncOutputRotationConnections()
    }

    func refreshCaptureRotationFromProvider() {
        guard let provider = rotationAngleProvider else { return }
        updateHorizonCaptureRotation(angle: provider.horizonLevelCaptureRotationAngle())
    }

    private func syncOutputRotationConnections() {
        guard !usesSimulatorFallback, isRunning else { return }
        if let conn = photoOutput.connection(with: .video) {
            applyCurrentInterfaceRotation(to: conn)
        }
        if let conn = videoOutput.connection(with: .video) {
            applyCurrentInterfaceRotation(to: conn)
        }
        if movieOutputAttached, let conn = movieOutput.connection(with: .video) {
            applyCurrentInterfaceRotation(to: conn)
        }
    }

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

    @discardableResult
    func startSession() async -> Bool {
        lastStartDiagnostic = nil
        guard await requestAccessIfNeeded() else {
            lastStartDiagnostic = CameraManagerError.permissionDenied.localizedDescription
            return false
        }
        if isRunning, session.isRunning { return true }

        session.beginConfiguration()
        session.sessionPreset = .photo

        for input in session.inputs {
            session.removeInput(input)
        }
        for output in session.outputs {
            session.removeOutput(output)
        }

        guard let device = Self.selectCaptureDevice() else {
            session.commitConfiguration()
            #if targetEnvironment(simulator)
            usesSimulatorFallback = true
            isRunning = true
            return true
            #else
            lastStartDiagnostic = CameraManagerError.noFrontCamera.localizedDescription
            return false
            #endif
        }
        usesSimulatorFallback = false
        captureDevice = device

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                throw CameraManagerError.configurationFailed
            }
            session.addInput(input)
        } catch {
            session.commitConfiguration()
            captureDevice = nil
            lastStartDiagnostic = (error as? LocalizedError)?.errorDescription
                ?? CameraManagerError.configurationFailed.localizedDescription
            return false
        }

        guard session.canAddOutput(photoOutput) else {
            session.commitConfiguration()
            captureDevice = nil
            lastStartDiagnostic = CameraManagerError.configurationFailed.localizedDescription
            return false
        }
        session.addOutput(photoOutput)
        if #available(iOS 17.0, *) {
            if let maxDim = device.activeFormat.supportedMaxPhotoDimensions.last {
                photoOutput.maxPhotoDimensions = maxDim
            }
        } else {
            photoOutput.isHighResolutionCaptureEnabled = true
        }

        if let photoConn = photoOutput.connection(with: .video) {
            applyCurrentInterfaceRotation(to: photoConn)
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
            applyCurrentInterfaceRotation(to: connection)
        }

        session.commitConfiguration()

        let captureSession = session
        await Task.detached {
            captureSession.startRunning()
        }.value
        isRunning = session.isRunning
        if !isRunning {
            lastStartDiagnostic = CameraManagerError.configurationFailed.localizedDescription
            captureDevice = nil
            return false
        }
        return true
    }

    /// Front camera for booth; Simulator scans additional device types when front is missing.
    private static func selectCaptureDevice() -> AVCaptureDevice? {
        if let front = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) {
            return front
        }
        #if targetEnvironment(simulator)
        let deviceTypes: [AVCaptureDevice.DeviceType] = [
            .builtInWideAngleCamera,
            .continuityCamera,
            .external,
        ]
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: deviceTypes,
            mediaType: .video,
            position: .unspecified
        )
        return discovery.devices.first
        #else
        return nil
        #endif
    }

    /// Landscape-oriented test shot when Simulator has no camera hardware.
    static func makeSimulatorSnapshot() -> UIImage {
        let landscape = BoothInterfaceOrientation.isLandscape
        let width: CGFloat = landscape ? 1920 : 1080
        let height: CGFloat = landscape ? 1080 : 1920
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
        return renderer.image { ctx in
            let colors: [UIColor] = [
                UIColor(red: 0.2, green: 0.45, blue: 0.85, alpha: 1),
                UIColor(red: 0.55, green: 0.25, blue: 0.72, alpha: 1),
            ]
            let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors.map(\.cgColor) as CFArray,
                locations: [0, 1]
            )!
            ctx.cgContext.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: width, y: height),
                options: []
            )
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: landscape ? 56 : 44),
                .foregroundColor: UIColor.white,
            ]
            let label = landscape ? "Simulator · landscape" : "Simulator · portrait"
            let size = (label as NSString).size(withAttributes: attrs)
            (label as NSString).draw(
                at: CGPoint(x: (width - size.width) / 2, y: (height - size.height) / 2),
                withAttributes: attrs
            )
        }
    }

    private func applyCurrentInterfaceRotation(to connection: AVCaptureConnection) {
        let angle = horizonCaptureRotationAngle
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    func stopSession() async {
        guard isRunning else { return }
        if usesSimulatorFallback {
            usesSimulatorFallback = false
            isRunning = false
            onVideoSampleBuffer = nil
            return
        }
        onVideoSampleBuffer = nil
        let captureSession = session
        await Task.detached {
            captureSession.stopRunning()
        }.value
        isRunning = false
    }

    func lockExposureFocusWhiteBalance() async throws {
        if usesSimulatorFallback { return }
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

        refreshCaptureRotationFromProvider()

        if usesSimulatorFallback {
            return Self.makeSimulatorSnapshot()
        }

        syncOutputRotationConnections()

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

    private func ensureMovieOutputAttached() throws {
        guard !usesSimulatorFallback else { return }
        guard isRunning else { throw CameraManagerError.notRunning }
        refreshCaptureRotationFromProvider()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if movieOutputAttached, session.outputs.contains(movieOutput) {
            syncOutputRotationConnections()
            return
        }
        guard session.canAddOutput(movieOutput) else { throw CameraManagerError.configurationFailed }
        session.addOutput(movieOutput)
        if let connection = movieOutput.connection(with: .video) {
            connection.automaticallyAdjustsVideoMirroring = false
            if connection.isVideoMirroringSupported {
                connection.isVideoMirrored = true
            }
            applyCurrentInterfaceRotation(to: connection)
        }
        movieOutputAttached = true
    }

    func recordClip(duration: TimeInterval) async throws -> URL {
        guard isRunning else { throw CameraManagerError.notRunning }

        let clipsDir = FileManager.default.temporaryDirectory.appendingPathComponent("vivitok-clips", isDirectory: true)
        try FileManager.default.createDirectory(at: clipsDir, withIntermediateDirectories: true)
        let outputURL = clipsDir.appendingPathComponent("\(UUID().uuidString).mov")

        if usesSimulatorFallback {
            return try await Self.writeSimulatorClip(to: outputURL, duration: duration)
        }

        try ensureMovieOutputAttached()
        syncOutputRotationConnections()

        if movieOutput.isRecording {
            movieOutput.stopRecording()
            try? await Task.sleep(for: .milliseconds(120))
        }

        return try await withCheckedThrowingContinuation { continuation in
            movieContinuation = continuation
            activeMovieURL = outputURL
            movieOutput.startRecording(to: outputURL, recordingDelegate: self)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let steps = 20
                for step in 1 ... steps {
                    try? await Task.sleep(
                        nanoseconds: UInt64(duration / Double(steps) * 1_000_000_000)
                    )
                    guard self.movieOutput.isRecording else { break }
                    // Progress is surfaced by BoothViewModel during recording subphase.
                    _ = step
                }
                if self.movieOutput.isRecording {
                    self.movieOutput.stopRecording()
                }
            }
        }
    }

    /// Short color-gradient clip when Simulator has no camera hardware.
    private static func writeSimulatorClip(to url: URL, duration: TimeInterval) async throws -> URL {
        try await Task.detached {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            let fps: Int32 = 15
            let frameCount = max(4, Int(duration * Double(fps)))
            let width = 720
            let height = 1280
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            let settings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
            ]
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
            input.expectsMediaDataInRealTime = false
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: input,
                sourcePixelBufferAttributes: [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                    kCVPixelBufferWidthKey as String: width,
                    kCVPixelBufferHeightKey as String: height,
                ]
            )
            guard writer.canAdd(input) else { throw CameraManagerError.captureFailed }
            writer.add(input)
            guard writer.startWriting() else { throw CameraManagerError.captureFailed }
            writer.startSession(atSourceTime: .zero)

            let frameDuration = CMTime(value: 1, timescale: fps)
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
            for index in 0 ..< frameCount {
                while !input.isReadyForMoreMediaData {
                    try await Task.sleep(nanoseconds: 2_000_000)
                }
                let image = renderer.image { ctx in
                    let hue = CGFloat(index) / CGFloat(frameCount)
                    UIColor(hue: hue, saturation: 0.55, brightness: 0.85, alpha: 1).setFill()
                    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.boldSystemFont(ofSize: 48),
                        .foregroundColor: UIColor.white,
                    ]
                    ("Simulator clip" as NSString).draw(
                        at: CGPoint(x: 40, y: height / 2),
                        withAttributes: attrs
                    )
                }
                guard let cg = image.cgImage,
                      let buffer = pixelBuffer(from: cg, width: width, height: height)
                else {
                    throw CameraManagerError.captureFailed
                }
                let time = CMTimeMultiply(frameDuration, multiplier: Int32(index))
                adaptor.append(buffer, withPresentationTime: time)
            }
            input.markAsFinished()
            await writer.finishWriting()
            guard writer.status == .completed else { throw CameraManagerError.captureFailed }
            return url
        }.value
    }

    private nonisolated static func pixelBuffer(from image: CGImage, width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        guard CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            nil,
            &buffer
        ) == kCVReturnSuccess,
            let pixelBuffer = buffer
        else { return nil }
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixelBuffer
    }
}

extension CameraManager: AVCaptureFileOutputRecordingDelegate {
    nonisolated func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        Task { @MainActor in
            if let error {
                movieContinuation?.resume(throwing: error)
                movieContinuation = nil
                activeMovieURL = nil
                return
            }
            movieContinuation?.resume(returning: outputFileURL)
            movieContinuation = nil
            activeMovieURL = nil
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
            image = image.correctedForActiveInterfaceOrientation()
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

    /// When AVFoundation still delivers portrait pixels in landscape UI (or the reverse), rotate to match interface.
    func correctedForActiveInterfaceOrientation() -> UIImage {
        let label = BoothInterfaceOrientation.currentLabel()
        let wantsLandscape = BoothInterfaceOrientation.isLandscape
        let pixelsLandscape = size.width > size.height
        guard wantsLandscape != pixelsLandscape else { return self }
        let degrees: CGFloat
        if wantsLandscape {
            degrees = label == "landscapeLeft" ? -90 : 90
        } else {
            degrees = -90
        }
        return rotated(byDegrees: degrees) ?? self
    }

    func rotated(byDegrees degrees: CGFloat) -> UIImage? {
        let radians = degrees * .pi / 180
        let swapsAxes = abs(degrees.truncatingRemainder(dividingBy: 180)) > 0.1
        let canvas = swapsAxes
            ? CGSize(width: size.height, height: size.width)
            : size
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: canvas, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.translateBy(x: canvas.width / 2, y: canvas.height / 2)
            cg.rotate(by: radians)
            draw(in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        }
    }
}