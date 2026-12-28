import CoreImage
import Metal
import UIKit

/// Shared Core Image context, adjustment graph, styles, and undo snapshots (off main actor).
actor ImageEditorEngine {
    private let context: CIContext
    private let styleProviders: [any StyleProvider]

    init(styleProviders: [any StyleProvider] = [
        CoreImageStyleProvider(),
        CoreMLStyleProvider(),
        CloudStyleProvider(),
    ]) {
        self.styleProviders = styleProviders
        if let device = MTLCreateSystemDefaultDevice() {
            context = CIContext(mtlDevice: device, options: [.cacheIntermediates: true])
        } else {
            context = CIContext(options: [.useSoftwareRenderer: false])
        }
    }

    func allStyles() -> [StyleDescriptor] {
        styleProviders.flatMap { $0.availableStyles() }
    }

    func style(for id: String) -> StyleDescriptor? {
        allStyles().first { $0.id == id }
    }

    /// Downscaled style preview for filter pills (< 50 ms target).
    func styleThumbnail(source: UIImage, style: StyleDescriptor, maxPixel: CGFloat = 128) async -> UIImage? {
        guard let base = ciImage(from: source, maxPixel: maxPixel) else { return nil }
        let styled: CIImage
        if style.id == "ci-none" {
            styled = base
        } else if style.isAvailable {
            do {
                styled = try await StyleProviderRouter.apply(style: style, to: base, providers: styleProviders)
            } catch {
                styled = base
            }
        } else {
            styled = base
        }
        return render(styled, maxPixel: maxPixel)
    }

    func renderEditedSlot(
        image: UIImage,
        adjustments: EditorAdjustments,
        styleId: String?,
        applyAutoEnhance: Bool = false,
        crop: EditorCropSettings = .identity,
        slotAspectRatio: CGFloat? = nil
    ) async throws -> UIImage {
        var source = image
        if let aspect = slotAspectRatio {
            if let cropped = EditorCropMath.croppedImage(from: image, aspectRatio: aspect, crop: crop) {
                source = cropped
            }
        }

        guard var ci = ciImage(from: source, maxPixel: nil) else {
            throw ImageEditorError.invalidImage
        }

        if applyAutoEnhance {
            for filter in ci.autoAdjustmentFilters(options: [.enhance: true]) {
                filter.setValue(ci, forKey: kCIInputImageKey)
                if let out = filter.outputImage {
                    ci = out
                }
            }
        }

        ci = applyAdjustments(adjustments, to: ci)

        if let styleId,
           let style = style(for: styleId),
           style.id != "ci-none",
           style.isAvailable {
            ci = try await StyleProviderRouter.apply(style: style, to: ci, providers: styleProviders)
        }

        guard let output = render(ci, maxPixel: nil) else {
            throw ImageEditorError.renderFailed
        }
        return output
    }

    // MARK: - Pipeline

    private func applyAdjustments(_ params: EditorAdjustments, to image: CIImage) -> CIImage {
        var out = image

        if params.exposure != 0, let filter = CIFilter(name: "CIExposureAdjust") {
            filter.setValue(out, forKey: kCIInputImageKey)
            filter.setValue(params.exposure * 1.2, forKey: kCIInputEVKey)
            out = filter.outputImage ?? out
        }

        if params.brightness != 0 || params.contrast != 0, let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(out, forKey: kCIInputImageKey)
            filter.setValue(params.brightness * 0.35, forKey: kCIInputBrightnessKey)
            filter.setValue(1 + params.contrast * 0.5, forKey: kCIInputContrastKey)
            out = filter.outputImage ?? out
        }

        if params.warmth != 0, let filter = CIFilter(name: "CITemperatureAndTint") {
            filter.setValue(out, forKey: kCIInputImageKey)
            let warm = params.warmth * 1200
            filter.setValue(CIVector(x: 6500 + warm, y: 0), forKey: "inputNeutral")
            filter.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
            out = filter.outputImage ?? out
        }

        if params.vignette > 0, let filter = CIFilter(name: "CIVignette") {
            filter.setValue(out, forKey: kCIInputImageKey)
            filter.setValue(params.vignette * 2.0, forKey: kCIInputIntensityKey)
            filter.setValue(1.2, forKey: kCIInputRadiusKey)
            out = filter.outputImage ?? out
        }

        return out.cropped(to: image.extent)
    }

    private func ciImage(from image: UIImage, maxPixel: CGFloat?) -> CIImage? {
        guard var ci = CIImage(image: image) ?? (image.cgImage.map { CIImage(cgImage: $0) }) else {
            return nil
        }
        if let maxPixel {
            ci = downscale(ci, maxPixel: maxPixel)
        }
        return ci
    }

    private func downscale(_ image: CIImage, maxPixel: CGFloat) -> CIImage {
        let extent = image.extent
        let longest = max(extent.width, extent.height)
        guard longest > maxPixel, longest > 0 else { return image }
        let scale = maxPixel / longest
        return image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }

    private func render(_ image: CIImage, maxPixel: CGFloat?) -> UIImage? {
        var ci = image
        if let maxPixel {
            ci = downscale(ci, maxPixel: maxPixel)
        }
        let rect = ci.extent
        guard let cg = context.createCGImage(ci, from: rect) else { return nil }
        return UIImage(cgImage: cg)
    }
}

enum ImageEditorError: LocalizedError {
    case invalidImage
    case renderFailed

    var errorDescription: String? {
        switch self {
        case .invalidImage: return "Could not load image for editing"
        case .renderFailed: return "Could not render edited photo"
        }
    }
}