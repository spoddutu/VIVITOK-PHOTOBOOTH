import CoreImage
import Foundation

/// Core Image artistic filters — target live pill thumbnails < 50 ms (downscaled input).
struct CoreImageStyleProvider: StyleProvider {
    let providerID = "coreimage"

    private static let styles: [StyleDescriptor] = [
        StyleDescriptor(id: "ci-none", displayName: "Original"),
        StyleDescriptor(id: "ci-noir", displayName: "Noir"),
        StyleDescriptor(id: "ci-sepia", displayName: "Vintage"),
        StyleDescriptor(id: "ci-comic", displayName: "Comic"),
        StyleDescriptor(id: "ci-sketch", displayName: "Sketch"),
        StyleDescriptor(id: "ci-halftone", displayName: "Halftone"),
        StyleDescriptor(id: "ci-posterize", displayName: "Posterize"),
    ]

    func availableStyles() -> [StyleDescriptor] { Self.styles }

    func apply(style: StyleDescriptor, to image: CIImage) async throws -> CIImage {
        switch style.id {
        case "ci-none":
            return image
        case "ci-noir":
            return Self.filtered(image, name: "CIPhotoEffectNoir")
        case "ci-sepia":
            return Self.tintedSepia(image)
        case "ci-comic":
            return Self.filtered(image, name: "CIComicEffect")
        case "ci-sketch":
            return Self.sketch(image)
        case "ci-halftone":
            return Self.halftone(image)
        case "ci-posterize":
            return Self.posterize(image)
        default:
            throw StyleProviderError.unknownStyle(style.id)
        }
    }

    // MARK: - Filters

    private static func filtered(_ image: CIImage, name: String) -> CIImage {
        guard let filter = CIFilter(name: name) else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        return filter.outputImage?.cropped(to: image.extent) ?? image
    }

    private static func tintedSepia(_ image: CIImage) -> CIImage {
        guard let filter = CIFilter(name: "CISepiaTone") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(0.72, forKey: kCIInputIntensityKey)
        return filter.outputImage?.cropped(to: image.extent) ?? image
    }

    private static func sketch(_ image: CIImage) -> CIImage {
        guard let edges = CIFilter(name: "CILineOverlay") else { return image }
        edges.setValue(image, forKey: kCIInputImageKey)
        edges.setValue(0.08, forKey: "inputNRNoiseLevel")
        edges.setValue(0.71, forKey: "inputNRSharpness")
        edges.setValue(1.0, forKey: kCIInputContrastKey)
        if let line = edges.outputImage {
            return line.cropped(to: image.extent)
        }
        return filtered(image, name: "CIPhotoEffectNoir")
    }

    private static func halftone(_ image: CIImage) -> CIImage {
        let mono = filtered(image, name: "CIPhotoEffectMono")
        guard let dots = CIFilter(name: "CIDotScreen") else { return mono }
        dots.setValue(mono, forKey: kCIInputImageKey)
        dots.setValue(25.0, forKey: "inputWidth")
        dots.setValue(6, forKey: "inputSharpness")
        dots.setValue(0, forKey: "inputAngle")
        return dots.outputImage?.cropped(to: image.extent) ?? mono
    }

    private static func posterize(_ image: CIImage) -> CIImage {
        guard let filter = CIFilter(name: "CIColorPosterize") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(6, forKey: "inputLevels")
        return filter.outputImage?.cropped(to: image.extent) ?? image
    }
}