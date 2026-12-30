import SwiftUI

/// After a finished layout: take another round or proceed to QR / print.
struct RoundCompleteView: View {
    @Bindable var viewModel: BoothViewModel

    var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.08, blue: 0.12).ignoresSafeArea()

            VStack(spacing: 28) {
                HStack {
                    ListeningStatusPill(status: viewModel.voiceSession.displayStatus)
                    Spacer()
                }
                .padding(.horizontal, 32)

                Text("Nice shots!")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                if viewModel.roundCompleteFromReviewTimeout {
                    Text("Time's up — your photos are ready.")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }

                if let seconds = viewModel.roundCompleteSecondsRemaining {
                    Text("Returning to start in \(seconds)s")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                }

                Text("Take more photos in a different style, or download and print what you have.")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)

                if viewModel.voiceCommandsEnabled {
                    Text("Say “yes” for more photos, or “no” to share and print.")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }

                if let preview = viewModel.lastCompletedRoundPreview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.2)))
                }

                if viewModel.completedRoundCount > 1 {
                    Text("\(viewModel.completedRoundCount) layouts saved this visit")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.7))
                }

                HStack(spacing: 20) {
                    Button {
                        viewModel.takeMorePhotos()
                    } label: {
                        Text("Take more photos")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .overlay(Capsule().stroke(.white.opacity(0.4), lineWidth: 2))
                    }

                    Button {
                        viewModel.proceedToPrintShare()
                    } label: {
                        Text(viewModel.activeManifest.printEnabled ? "Download & print" : "Download photos")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(.white, in: Capsule())
                    }
                }
                .padding(.horizontal, 40)
                .padding(.top, 12)
            }
        }
    }
}