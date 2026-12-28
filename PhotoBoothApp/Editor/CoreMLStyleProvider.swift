import CoreImage
import CoreML
import Foundation
import Vision

/// Bundled `.mlmodelc` style transfer when present; CI fallbacks for simulator / missing assets.
struct CoreMLStyleProvider: StyleProvider {
    let providerID = "coreml"

    private static let styles: [StyleDescriptor] = [
        StyleDescriptor(id: "ml-oil", displayName: "Oil"),
        StyleDescriptor(id: "ml-watercolor", displayName: "Watercolor"),
        StyleDescriptor(id: "ml-charcoal", displayName: "Charcoal"),
        StyleDescriptor(id: "ml-popart", displayName: "Pop Art"),
    ]

    private static let modelNames: [String: String] = [
        "ml-oil": "StyleOil",
        "ml-watercolor": "StyleWatercolor",
        "ml-charcoal": "StyleCharcoal",
        "ml-popart": "StylePopArt",
    ]

    func availableStyles() -> [StyleDescriptor] { Self.styles }

    func apply(style: StyleDescriptor, to image: CIImage) async throws -> CIImage {
        guard Self.modelNames[style.id] != nil else {
            throw StyleProviderError.unknownStyle(style.id)
        }

        return await Task.detached(priority: .userInitiated) {
            if let modelName = Self.modelNames[style.id],
               let url = Bundle.main.url(forResource: modelName, withExtension: "mlmodelc"),
               let mlModel = try? MLModel(contentsOf: url),
               let vnModel = try? VNCoreMLModel(for: mlModel),
               let styled = Self.runVision(model: vnModel, image: image) {
                return styled
            }
            return Self.fallback(styleId: style.id, image: image)
        }.value
    }

    private static func runVision(model: VNCoreMLModel, image: CIImage) -> CIImage? {
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        try? handler.perform([request])
        guard let observation = request.results?.first as? VNPixelBufferObservation else {
            return nil
        }
        return CIImage(cvPixelBuffer: observation.pixelBuffer)
    }

    private static func fallback(styleId: String, image: CIImage) -> CIImage {
        switch styleId {
        case "ml-oil":
            return crystallize(image, radius: 8)
        case "ml-watercolor":
            return watercolor(image)
        case "ml-charcoal":
            return charcoal(image)
        case "ml-popart":
            return popArt(image)
        default:
            return image
        }
    }

    private static func crystallize(_ image: CIImage, radius: Float) -> CIImage {
        guard let filter = CIFilter(name: "CICrystallize") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        return filter.outputImage?.cropped(to: image.extent) ?? image
    }

    private static func watercolor(_ image: CIImage) -> CIImage {
        guard let blur = CIFilter(name: "CIGaussianBlur") else { return image }
        blur.setValue(image, forKey: kCIInputImageKey)
        blur.setValue(3.2, forKey: kCIInputRadiusKey)
        let blurred = blur.outputImage?.cropped(to: image.extent) ?? image

        guard let controls = CIFilter(name: "CIColorControls") else { return blurred }
        controls.setValue(blurred, forKey: kCIInputImageKey)
        controls.setValue(1.35, forKey: kCIInputSaturationKey)
        controls.setValue(0.05, forKey: kCIInputContrastKey)
        return controls.outputImage?.cropped(to: image.extent) ?? blurred
    }

    private static func charcoal(_ image: CIImage) -> CIImage {
        guard let edges = CIFilter(name: "CILineOverlay") else { return image }
        edges.setValue(image, forKey: kCIInputImageKey)
        edges.setValue(0.05, forKey: "inputNRNoiseLevel")
        edges.setValue(0.85, forKey: "inputNRSharpness")
        edges.setValue(1.1, forKey: kCIInputContrastKey)
        return edges.outputImage?.cropped(to: image.extent) ?? image
    }

    private static func popArt(_ image: CIImage) -> CIImage {
        guard let poster = CIFilter(name: "CIColorPosterize") else { return image }
        poster.setValue(image, forKey: kCIInputImageKey)
        poster.setValue(4, forKey: "inputLevels")
        let posterized = poster.outputImage?.cropped(to: image.extent) ?? image

        guard let controls = CIFilter(name: "CIColorControls") else { return posterized }
        controls.setValue(posterized, forKey: kCIInputImageKey)
        controls.setValue(1.5, forKey: kCIInputSaturationKey)
        return controls.outputImage?.cropped(to: image.extent) ?? posterized
    }
}