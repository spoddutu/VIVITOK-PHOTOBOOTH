import SwiftUI

struct FeedbackView: View {
    static let complimentTags = VoiceParseContext.defaultComplimentTags

    let googleReviewURL: String?
    let secondsRemaining: Int?
    var voiceStatus: VoiceListeningDisplayStatus = .off
    @Binding var rating: Int
    @Binding var selectedTags: Set<String>
    let onSubmit: (Int, [String]) -> Void
    let onFinish: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.1, green: 0.12, blue: 0.25), Color(red: 0.2, green: 0.08, blue: 0.22)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                HStack {
                    ListeningStatusPill(status: voiceStatus)
                    Spacer()
                }

                if let secondsRemaining {
                    Text("Resetting in \(secondsRemaining)s")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                }

                Text("Thank you!")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)

                Text("Leave a rating on the screen.")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)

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

                FlowLayout(spacing: 10) {
                    ForEach(Self.complimentTags, id: \.self) { tag in
                        let selected = selectedTags.contains(tag)
                        Button {
                            if selected {
                                selectedTags.remove(tag)
                            } else {
                                selectedTags.insert(tag)
                            }
                        } label: {
                            Text(tag)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(selected ? Color.white : Color.white.opacity(0.15), in: Capsule())
                                .foregroundStyle(selected ? Color(red: 0.12, green: 0.05, blue: 0.22) : .white)
                        }
                    }
                }
                .padding(.horizontal, 8)

                if rating == 5, let googleReviewURL, let qr = QRCodeGenerator.image(from: googleReviewURL) {
                    VStack(spacing: 8) {
                        Text("Leave us a Google review")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Image(uiImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 160, height: 160)
                            .padding(8)
                            .background(.white, in: RoundedRectangle(cornerRadius: 12))
                    }
                }

                Button {
                    finish()
                } label: {
                    Text("Finish")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                        .frame(maxWidth: 320)
                        .padding(.vertical, 18)
                        .background(.white, in: Capsule())
                }
                .disabled(rating == 0)
                .opacity(rating == 0 ? 0.5 : 1)
            }
            .padding(24)
        }
    }

    private func finish() {
        guard rating > 0 else { return }
        onSubmit(rating, Array(selectedTags))
        onFinish()
    }
}

/// Simple wrapping tag row for feedback chips.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}