import CoreGraphics
import UIKit

enum EditorCropMath {
    /// Pixel-space crop rect for aspect-fill framing with zoom and recenter.
    static func cropRect(imagePixelSize: CGSize, aspectRatio: CGFloat, crop: EditorCropSettings) -> CGRect {
        let iw = imagePixelSize.width
        let ih = imagePixelSize.height
        guard iw > 0, ih > 0, aspectRatio > 0 else {
            return CGRect(origin: .zero, size: imagePixelSize)
        }

        let imageAspect = iw / ih
        var cropW: CGFloat
        var cropH: CGFloat
        if imageAspect > aspectRatio {
            cropH = ih
            cropW = ih * aspectRatio
        } else {
            cropW = iw
            cropH = iw / aspectRatio
        }

        let zoom = CGFloat(min(max(crop.zoom, 1), 4))
        cropW /= zoom
        cropH /= zoom

        let maxOffsetX = max((iw - cropW) / 2, 0)
        let maxOffsetY = max((ih - cropH) / 2, 0)
        let cx = iw / 2 + CGFloat(crop.offsetX) * maxOffsetX
        let cy = ih / 2 + CGFloat(crop.offsetY) * maxOffsetY

        var x = cx - cropW / 2
        var y = cy - cropH / 2
        x = max(0, min(x, iw - cropW))
        y = max(0, min(y, ih - cropH))
        return CGRect(x: x, y: y, width: cropW, height: cropH)
    }

    static func pixelSize(of image: UIImage) -> CGSize? {
        guard let cg = image.cgImage else { return nil }
        return CGSize(width: cg.width, height: cg.height)
    }

    static func croppedImage(from image: UIImage, aspectRatio: CGFloat, crop: EditorCropSettings) -> UIImage? {
        guard let pixelSize = pixelSize(of: image) else { return nil }
        let rect = cropRect(imagePixelSize: pixelSize, aspectRatio: aspectRatio, crop: crop).integral
        guard let cg = image.cgImage?.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }
}