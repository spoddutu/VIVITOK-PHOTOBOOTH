import Foundation
import UIKit

enum TemplateCompositorError: LocalizedError {
    case missingSlotImage(String)
    case overlayLoadFailed
    case renderFailed

    var errorDescription: String? {
        switch self {
        case .missingSlotImage(let id): return "Missing photo for slot \(id)"
        case .overlayLoadFailed: return "Could not load overlay PNG"
        case .renderFailed: return "Compositing failed"
        }
    }
}

/// Core Graphics compositing off the main actor; target < 200 ms.
actor TemplateCompositor {
    private let loader = TemplateLoader()

    func composite(
        template: EventTemplate,
        slotImages: [String: UIImage],
        templatesDirectory: URL? = nil
    ) async throws -> UIImage {
        try await Task.detached(priority: .userInitiated) {
            try Self.render(
                template: template,
                slotImages: slotImages,
                templatesDirectory: templatesDirectory,
                loader: TemplateLoader()
            )
        }.value
    }

    nonisolated private static func render(
        template: EventTemplate,
        slotImages: [String: UIImage],
        templatesDirectory: URL?,
        loader: TemplateLoader
    ) throws -> UIImage {
        let width = CGFloat(template.canvas.widthPx)
        let height = CGFloat(template.canvas.heightPx)
        let scale: CGFloat = 1
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        let composed = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

            for slot in template.slots {
                guard let photo = slotImages[slot.id], let cgPhoto = photo.cgImage else { continue }
                let rect = CGRect(x: slot.x, y: slot.y, width: slot.width, height: slot.height)
                drawPhoto(cgPhoto, in: rect, mirror: slot.shouldMirrorCrop, rotation: slot.rotation, context: ctx.cgContext)
            }

            if let overlay = try? loader.overlayImage(
                named: template.overlay.assetPath,
                templatesDirectory: templatesDirectory
            ),
               let cgOverlay = overlay.cgImage {
                ctx.cgContext.draw(cgOverlay, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        return composed
    }

    nonisolated private static func drawPhoto(
        _ cgImage: CGImage,
        in rect: CGRect,
        mirror: Bool,
        rotation: Double,
        context: CGContext
    ) {
        context.saveGState()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        context.translateBy(x: center.x, y: center.y)
        if rotation != 0 {
            context.rotate(by: CGFloat(rotation * .pi / 180))
        }
        if mirror {
            context.scaleBy(x: -1, y: 1)
        }

        let aspect = CGFloat(cgImage.width) / CGFloat(cgImage.height)
        var draw = rect
        draw.origin = CGPoint(x: -rect.width / 2, y: -rect.height / 2)
        let targetAspect = rect.width / rect.height
        if aspect > targetAspect {
            let h = rect.width / aspect
            draw = CGRect(x: -rect.width / 2, y: -h / 2, width: rect.width, height: h)
        } else {
            let w = rect.height * aspect
            draw = CGRect(x: -w / 2, y: -rect.height / 2, width: w, height: rect.height)
        }
        context.clip(to: CGRect(x: -rect.width / 2, y: -rect.height / 2, width: rect.width, height: rect.height))
        let uiPhoto = UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        uiPhoto.draw(in: draw)
        context.restoreGState()
    }
}