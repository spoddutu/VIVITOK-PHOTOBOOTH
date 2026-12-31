import AVKit
import ImageIO
import SwiftUI
struct AnimatedReviewView: View {
    @Bindable var viewModel: BoothViewModel
    let mode: EventTemplate.CaptureMode

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 20) {
                HStack {
                    ListeningStatusPill(status: viewModel.voiceSession.displayStatus)
                    Spacer()
                }
                .padding(.horizontal, 24)

                Text(mode.guestDisplayName)
                    .font(.title.weight(.bold))
                    .foregroundStyle(.white)

                if let url = viewModel.animatedPreviewURL {
                    preview(for: url)
                        .frame(maxHeight: 520)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal, 20)
                } else {
                    ProgressView()
                        .tint(.white)
                        .frame(height: 320)
                }

                HStack(spacing: 20) {
                    Button {
                        viewModel.retakeAnimatedClip()
                    } label: {
                        Text("Retake")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .overlay(Capsule().stroke(.white.opacity(0.5), lineWidth: 2))
                    }

                    Button {
                        viewModel.looksGood()
                    } label: {
                        Text("Looks Good")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(.white, in: Capsule())
                    }
                    .disabled(viewModel.animatedPreviewURL == nil)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 24)
            }
        }
    }

    @ViewBuilder
    private func preview(for url: URL) -> some View {
        switch mode {
        case .boomerang:
            LoopingVideoPreview(url: url)
        case .gifLoop:
            AnimatedGIFFileView(url: url)
        default:
            EmptyView()
        }
    }
}

private struct LoopingVideoPreview: View {
    let url: URL
    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?

    var body: some View {
        VideoPlayer(player: player)
            .onAppear {
                let item = AVPlayerItem(url: url)
                let queue = AVQueuePlayer(playerItem: item)
                looper = AVPlayerLooper(player: queue, templateItem: item)
                player = queue
                queue.play()
            }
            .onDisappear {
                player?.pause()
                player = nil
                looper = nil
            }
    }
}

private struct AnimatedGIFFileView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> UIImageView {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.image = Self.animatedImage(from: url)
        return imageView
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {
        uiView.image = Self.animatedImage(from: url)
    }

    private static func animatedImage(from url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let frameCount = CGImageSourceGetCount(source)
        guard frameCount > 0 else { return nil }
        var frames: [UIImage] = []
        var totalDuration: Double = 0
        for index in 0 ..< frameCount {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: cgImage))
            let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double)
                ?? 0.1
            totalDuration += max(delay, 0.02)
        }
        guard !frames.isEmpty else { return nil }
        return UIImage.animatedImage(with: frames, duration: totalDuration)
    }
}