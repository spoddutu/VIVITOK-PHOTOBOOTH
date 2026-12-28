import SwiftUI

/// Subtle mic indicator for session-scoped voice (requirements §2.C).
struct ListeningStatusPill: View {
    let status: VoiceListeningDisplayStatus
    @State private var pulse = false

    var body: some View {
        if status != .off {
            HStack(spacing: 8) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 10, height: 10)
                    .scaleEffect(status == .listening && pulse ? 1.25 : 1)
                    .opacity(status == .listening && pulse ? 0.65 : 1)
                    .animation(
                        status == .listening
                            ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true)
                            : .default,
                        value: pulse
                    )

                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.black.opacity(0.38), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 1))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityLabel)
            .onAppear {
                pulse = true
            }
        }
    }

    private var label: String {
        switch status {
        case .off:
            return ""
        case .listening:
            return "Listening"
        case .paused:
            return "Mic paused"
        }
    }

    private var dotColor: Color {
        switch status {
        case .off:
            return .clear
        case .listening:
            return Color(red: 0.35, green: 0.85, blue: 0.55)
        case .paused:
            return Color.orange.opacity(0.85)
        }
    }

    private var accessibilityLabel: String {
        switch status {
        case .off:
            return "Voice off"
        case .listening:
            return "Voice listening"
        case .paused:
            return "Voice paused"
        }
    }
}