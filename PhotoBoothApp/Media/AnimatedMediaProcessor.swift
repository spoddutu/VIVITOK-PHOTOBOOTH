import AVFoundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

struct AnimatedCaptureResult: Sendable {
    let mediaFileURL: URL
    let poster: UIImage
}

enum AnimatedMediaProcessorError: LocalizedError {
    case noFrames
    case exportFailed
    case gifEncodingFailed

    var errorDescription: String? {
        switch self {
        case .noFrames: return "No video frames to encode."
        case .exportFailed: return "Could not export animated media."
        case .gifEncodingFailed: return "Could not create GIF."
        }
    }
}

/// Off-main encode: forward clip → boomerang MP4 or optimized GIF.
enum AnimatedMediaProcessor: Sendable {
    static func process(
        forwardClipURL: URL,
        mode: EventTemplate.CaptureMode
    ) async throws -> AnimatedCaptureResult {
        try await Task.detached(priority: .userInitiated) {
            try await encode(forwardClipURL: forwardClipURL, mode: mode)
        }.value
    }

    private static func encode(
        forwardClipURL: URL,
        mode: EventTemplate.CaptureMode
    ) async throws -> AnimatedCaptureResult {
        let frames = try extractSampleFrames(from: forwardClipURL, maxCount: ClipCaptureConfiguration.sampleFrameCount)
        guard let first = frames.first else { throw AnimatedMediaProcessorError.noFrames }
        let poster = UIImage(cgImage: first)

        let outputURL = forwardClipURL.deletingLastPathComponent()
            .appendingPathComponent("\(mode.rawValue)-\(UUID().uuidString)")

        switch mode {
        case .boomerang:
            let url = outputURL.appendingPathExtension("mp4")
            try await writeBoomerangMP4(frames: frames, to: url)
            return AnimatedCaptureResult(mediaFileURL: url, poster: poster)
        case .gifLoop:
            let url = outputURL.appendingPathExtension("gif")
            try writeGIF(frames: frames, to: url)
            return AnimatedCaptureResult(mediaFileURL: url, poster: poster)
        default:
            throw AnimatedMediaProcessorError.exportFailed
        }
    }

  // MARK: - Frame extraction

    private static func extractSampleFrames(from videoURL: URL, maxCount: Int) throws -> [CGImage] {
        let asset = AVURLAsset(url: videoURL)
        let duration = CMTimeGetSeconds(asset.duration)
        guard duration > 0.05 else { throw AnimatedMediaProcessorError.noFrames }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        let maxWidth = ClipCaptureConfiguration.exportVideoMaxWidth
        generator.maximumSize = CGSize(width: maxWidth, height: maxWidth * 2)

        var images: [CGImage] = []
        let count = max(2, min(maxCount, Int(duration * 15)))
        for index in 0 ..< count {
            let seconds = duration * Double(index) / Double(max(count - 1, 1))
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            var actual = CMTime.zero
            if let cg = try? generator.copyCGImage(at: time, actualTime: &actual) {
                images.append(cg)
            }
        }
        return images
    }

  // MARK: - Boomerang MP4

    private static func writeBoomerangMP4(frames: [CGImage], to url: URL) async throws {
        let sequence = frames + frames.dropLast().reversed()
        try await writeVideo(from: sequence, to: url, fps: 15)
    }

    private static func writeVideo(from frames: [CGImage], to url: URL, fps: Int32) async throws {
        guard let first = frames.first else { throw AnimatedMediaProcessorError.noFrames }
        let width = first.width & ~1
        let height = first.height & ~1
        guard width > 0, height > 0 else { throw AnimatedMediaProcessorError.exportFailed }

        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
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
        guard writer.canAdd(input) else { throw AnimatedMediaProcessorError.exportFailed }
        writer.add(input)
        guard writer.startWriting() else { throw AnimatedMediaProcessorError.exportFailed }
        writer.startSession(atSourceTime: .zero)

        let frameDuration = CMTime(value: 1, timescale: fps)
        var frameIndex: Int64 = 0
        for cgImage in frames {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 2_000_000)
            }
            guard let buffer = pixelBuffer(from: cgImage, width: width, height: height) else {
                throw AnimatedMediaProcessorError.exportFailed
            }
            let presentation = CMTimeMultiply(frameDuration, multiplier: Int32(frameIndex))
            adaptor.append(buffer, withPresentationTime: presentation)
            frameIndex += 1
        }

        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw AnimatedMediaProcessorError.exportFailed }
    }

  // MARK: - GIF

    private static func writeGIF(frames: [CGImage], to url: URL) throws {
        let maxWidth = ClipCaptureConfiguration.gifMaxWidthPx
        let fps = ClipCaptureConfiguration.gifFramesPerSecond
        let step = max(1, frames.count / max(1, Int(ClipCaptureConfiguration.recordDurationSeconds) * fps))
        let sampled = stride(from: 0, to: frames.count, by: step).map { frames[$0] }

        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }

        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.gif.identifier as CFString,
            sampled.count,
            nil
        ) else {
            throw AnimatedMediaProcessorError.gifEncodingFailed
        }

        let frameProperties = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: 1.0 / Double(fps),
            ],
        ] as CFDictionary
        let fileProperties = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFLoopCount: 0,
            ],
        ] as CFDictionary

        CGImageDestinationSetProperties(destination, fileProperties)

        for cg in sampled {
            let scaled = scale(cg, maxWidth: maxWidth)
            CGImageDestinationAddImage(destination, scaled, frameProperties)
        }

        guard CGImageDestinationFinalize(destination) else {
            throw AnimatedMediaProcessorError.gifEncodingFailed
        }
    }

    private static func scale(_ image: CGImage, maxWidth: Int) -> CGImage {
        guard image.width > maxWidth else { return image }
        let scale = CGFloat(maxWidth) / CGFloat(image.width)
        let height = Int(CGFloat(image.height) * scale)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: maxWidth,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: maxWidth, height: height))
        return ctx.makeImage() ?? image
    }

    private static func pixelBuffer(from image: CGImage, width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
        ]
        guard CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            attrs as CFDictionary,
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

        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixelBuffer
    }
}