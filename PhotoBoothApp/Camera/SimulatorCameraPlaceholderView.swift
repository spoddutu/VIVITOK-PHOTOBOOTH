import SwiftUI

/// Shown when no `AVCaptureDevice` exists on Simulator (Features → Camera can enable a real feed).
struct SimulatorCameraPlaceholderView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.15, green: 0.22, blue: 0.38),
                    Color(red: 0.35, green: 0.18, blue: 0.42),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 16) {
                Image(systemName: "person.fill.viewfinder")
                    .font(.system(size: 88))
                    .foregroundStyle(.white.opacity(0.85))
                Text("Simulator camera")
                    .font(.title.weight(.bold))
                    .foregroundStyle(.white)
                Text("Tap to Snap uses a test photo.\nFor a live feed: Simulator → Features → Camera.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 32)
            }
        }
    }
}