import SwiftUI

/// Safe-zone guide overlay on the live mirror preview.
struct SafeFrameGuide: View {
    var body: some View {
        GeometryReader { geo in
            let normalized = SafeFrameGeometry.safeRectNormalized(containerSize: geo.size)
            let rect = CGRect(
                x: normalized.origin.x * geo.size.width,
                y: normalized.origin.y * geo.size.height,
                width: normalized.width * geo.size.width,
                height: normalized.height * geo.size.height
            )
            ZStack {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(Color.white.opacity(0.85), lineWidth: 3)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)

                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(Color.black.opacity(0.25), lineWidth: 1)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .allowsHitTesting(false)
    }
}