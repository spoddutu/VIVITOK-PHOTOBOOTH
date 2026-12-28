import CoreGraphics

/// Normalized safe-zone geometry matching `SafeFrameGuide` on the live preview.
enum SafeFrameGeometry {
    static let insetRatio: CGFloat = 0.08

    /// Top-left normalized rect `(0–1)` for the given container size.
    static func safeRectNormalized(containerSize: CGSize) -> CGRect {
        guard containerSize.width > 0, containerSize.height > 0 else {
            return CGRect(x: 0.1, y: 0.12, width: 0.8, height: 0.76)
        }
        let w = containerSize.width
        let h = containerSize.height
        let inset = w * insetRatio
        return CGRect(
            x: inset / w,
            y: (inset * 1.2) / h,
            width: (w - inset * 2) / w,
            height: (h - inset * 2.4) / h
        )
    }
}