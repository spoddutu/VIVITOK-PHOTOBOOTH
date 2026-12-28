import SwiftUI

struct LiveCaptureView: View {
    @Bindable var viewModel: BoothViewModel

    var body: some View {
        ZStack {
            Group {
                if viewModel.camera.usesSimulatorFallback {
                    SimulatorCameraPlaceholderView()
                } else {
                    CameraPreviewView(
                        session: viewModel.camera.session,
                        captureDevice: viewModel.camera.previewDevice,
                        camera: viewModel.camera,
                        onHorizonCaptureRotation: { angle in
                            viewModel.camera.updateHorizonCaptureRotation(angle: angle)
                        }
                    )
                }
            }
            .ignoresSafeArea()
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
                viewModel.camera.refreshCaptureRotationFromProvider()
                NotificationCenter.default.post(name: .boothInterfaceOrientationDidChange, object: nil)
            }

            SafeFrameGuide()

            VStack {
                HStack {
                    ListeningStatusPill(status: viewModel.voiceSession.displayStatus)
                    Spacer()
                }
                headerBar
                poseHintBanner
                Spacer()
                if case .capturing(let sub) = viewModel.state {
                    captureOverlay(subphase: sub)
                } else {
                    snapControls
                }
            }
            .padding()
        }
    }

    @ViewBuilder
    private var poseHintBanner: some View {
        if let pose = viewModel.selectedPoseDescriptor {
            HStack(spacing: 12) {
                if let image = viewModel.poseHintImage() {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pose hint")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                    Text(pose.displayTitle)
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                Spacer()
            }
            .padding(12)
            .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var headerBar: some View {
        HStack {
            Button("Cancel") {
                Task { await viewModel.cancelToIdle() }
            }
            .font(.title3.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.black.opacity(0.35), in: Capsule())

            Spacer()

            Text(viewModel.progressText)
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.black.opacity(0.35), in: Capsule())
        }
    }

    private var snapControls: some View {
        VStack(spacing: 20) {
            Text("Line up inside the frame")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .shadow(radius: 4)

            Button {
                viewModel.tapSnap()
            } label: {
                Text("Tap to Snap")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 280, height: 280)
                    .background(
                        Circle()
                            .fill(Color(red: 0.9, green: 0.2, blue: 0.45))
                            .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
                    )
                    .overlay(Circle().strokeBorder(.white, lineWidth: 6))
            }
            .accessibilityLabel("Tap to Snap")
        }
        .padding(.bottom, 48)
    }

    @ViewBuilder
    private func captureOverlay(subphase: CaptureSubphase) -> some View {
        switch subphase {
        case .countdown(let remaining):
            Text("\(remaining)")
                .font(.system(size: 160, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 20)
                .padding(.bottom, 120)
                .accessibilityLabel("Countdown \(remaining)")

        case .shutter:
            Color.white
                .opacity(0.85)
                .ignoresSafeArea()
                .allowsHitTesting(false)

        case .processing:
            ProgressView("Saving…")
                .font(.title2)
                .tint(.white)
                .foregroundStyle(.white)
                .padding(32)
                .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 16))
                .padding(.bottom, 120)
        }
    }
}