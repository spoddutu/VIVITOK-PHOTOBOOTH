import SwiftUI

/// Swipeable pose cue cards before live capture (requirements §2.A).
struct PoseInspirationView: View {
    @Bindable var viewModel: BoothViewModel
    @State private var pageIndex = 0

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

            VStack(spacing: 20) {
                HStack {
                    ListeningStatusPill(status: viewModel.voiceSession.displayStatus)
                    Spacer()
                }
                .padding(.horizontal, 32)

                Text("Pose inspiration")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("Swipe for ideas, then continue to take photos.")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                setupToolbar

                TabView(selection: $pageIndex) {
                    ForEach(Array(viewModel.poseInspirationPoses.enumerated()), id: \.element.id) { index, pose in
                        posePage(pose)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
                .frame(maxHeight: 480)
                .onChange(of: pageIndex) { _, newValue in
                    viewModel.setPoseGalleryPage(index: newValue)
                }
                .onAppear {
                    pageIndex = viewModel.poseGalleryPageIndex
                }

                Button {
                    viewModel.continueFromPoseGallery()
                } label: {
                    Text("Continue to photos")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                        .frame(maxWidth: 420)
                        .padding(.vertical, 18)
                        .background(.white, in: Capsule())
                }
                .padding(.top, 8)
            }
            .padding(.vertical, 28)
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
    private func posePage(_ pose: PoseDescriptor) -> some View {
        VStack(spacing: 16) {
            if let image = viewModel.poseThumbnail(for: pose) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
            } else {
                Image(systemName: "figure.stand")
                    .font(.system(size: 120))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(height: 280)
            }

            Text(pose.displayTitle)
                .font(.title.weight(.semibold))
                .foregroundStyle(.white)

            if let hint = pose.ttsHint, !hint.isEmpty {
                Button("Play hint") {
                    viewModel.speakPoseHint(hint)
                }
                .font(.headline)
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.white.opacity(0.15), in: Capsule())
            }
        }
        .padding(.horizontal, 40)
    }
}