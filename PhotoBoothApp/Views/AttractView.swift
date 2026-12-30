import SwiftUI

struct AttractView: View {
    let eventName: String
    let rentalContactInfo: String
    let onStart: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.12, green: 0.05, blue: 0.22), Color(red: 0.45, green: 0.1, blue: 0.35)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 32) {
                Spacer()
                Text("VIVITOK")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                Text(eventName)
                    .font(.system(size: 56, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)

                Text(rentalContactInfo)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 48)

                Spacer()

                Button(action: onStart) {
                    Text("Tap to Start")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                        .frame(maxWidth: 480)
                        .padding(.vertical, 28)
                        .background(.white, in: Capsule())
                        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                }
                .padding(.bottom, 80)
                .accessibilityLabel("Tap to Start")
            }
        }
    }
}