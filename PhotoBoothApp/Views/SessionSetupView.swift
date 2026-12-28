import SwiftUI

struct SessionSetupView: View {
    @Bindable var viewModel: BoothViewModel
    let step: SessionSetupStep

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.08, blue: 0.22),
                    Color(red: 0.35, green: 0.12, blue: 0.32),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                HStack {
                    ListeningStatusPill(status: viewModel.voiceSession.displayStatus)
                    Spacer()
                }

                Text(stepTitle)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                setupToolbar

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 20)], spacing: 20) {
                        ForEach(viewModel.setupChoices) { choice in
                            setupTile(choice)
                        }
                    }
                    .padding(.horizontal, 32)
                }
            }
            .padding(.vertical, 28)
        }
    }

    private var stepTitle: String {
        switch step {
        case .captureMode: return "Choose your photo style"
        case .template: return "Pick a frame layout"
        case .pose: return "Pose inspiration"
        }
    }

    private var setupToolbar: some View {
        HStack {
            if viewModel.canSetupGoBack {
                Button("Back") {
                    viewModel.setupBack()
                }
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.white.opacity(0.15), in: Capsule())
            }

            Spacer()

            Button("Cancel") {
                Task { await viewModel.cancelToIdle() }
            }
            .font(.title3.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.black.opacity(0.25), in: Capsule())
        }
        .padding(.horizontal, 32)
    }

    @ViewBuilder
    private func setupTile(_ choice: SessionSetupChoice) -> some View {
        Button {
            viewModel.selectSetupChoice(choice)
        } label: {
            VStack(spacing: 12) {
                tileArtwork(for: choice)
                Text(choice.displayTitle)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(20)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func tileArtwork(for choice: SessionSetupChoice) -> some View {
        switch choice {
        case .captureMode:
            Image(systemName: "camera.fill")
                .font(.system(size: 56))
                .foregroundStyle(.white.opacity(0.9))
                .frame(height: 120)
        case .template(let entry):
            if let image = viewModel.templateThumbnail(for: entry) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 160, maxHeight: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Image(systemName: "rectangle.on.rectangle.angled")
                    .font(.system(size: 56))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(height: 120)
            }
        case .pose(let pose):
            if let image = viewModel.poseThumbnail(for: pose) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 140, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Image(systemName: "figure.stand")
                    .font(.system(size: 56))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(height: 120)
            }
        }
    }
}