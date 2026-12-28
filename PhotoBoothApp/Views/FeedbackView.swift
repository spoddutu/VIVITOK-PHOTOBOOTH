import SwiftUI

/// Phase 3 adds persistence and auto-reset. Phase 1 stub returns to attract.
struct FeedbackView: View {
    @State private var rating = 0
    let onFinish: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.1, green: 0.12, blue: 0.25), Color(red: 0.2, green: 0.08, blue: 0.22)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 32) {
                Text("How was it?")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)

                HStack(spacing: 16) {
                    ForEach(1 ... 5, id: \.self) { star in
                        Button {
                            rating = star
                        } label: {
                            Image(systemName: star <= rating ? "star.fill" : "star")
                                .font(.system(size: 44))
                                .foregroundStyle(.yellow)
                        }
                        .accessibilityLabel("\(star) stars")
                    }
                }

                Button(action: onFinish) {
                    Text("Finish")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                        .frame(maxWidth: 320)
                        .padding(.vertical, 18)
                        .background(.white, in: Capsule())
                }
            }
        }
    }
}