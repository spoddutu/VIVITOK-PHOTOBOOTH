import SwiftUI

/// Safe-zone guide overlay on the live mirror preview.
struct SafeFrameGuide: View {
    var insetRatio: CGFloat = 0.08

    var body: some View {
        GeometryReader { geo in
            let inset = geo.size.width * insetRatio
            let rect = CGRect(
                x: inset,
                y: inset * 1.2,
                width: geo.size.width - inset * 2,
                height: geo.size.height - inset * 2.4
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