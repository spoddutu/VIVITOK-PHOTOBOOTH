import SwiftUI

struct EditReviewView: View {
    @Bindable var viewModel: BoothViewModel

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 24) {
                Text("Your photos")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)

                if let composite = viewModel.compositePreview {
                    Image(uiImage: composite)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay {
                            slotTapOverlay(template: viewModel.template, composite: composite)
                        }
                        .padding(.horizontal, 24)
                        .shadow(radius: 12)
                } else {
                    ProgressView("Building preview…")
                        .tint(.white)
                        .foregroundStyle(.white)
                }

                Text("Tap any photo area to retake that shot")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.8))

                Button {
                    viewModel.looksGood()
                } label: {
                    Text("Looks Good")
                        .font(.title.weight(.bold))
                        .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
                        .frame(maxWidth: 400)
                        .padding(.vertical, 20)
                        .background(.white, in: Capsule())
                }
                .padding(.top, 8)
                .disabled(viewModel.compositePreview == nil)
            }
            .padding(.vertical, 32)
        }
    }

    @ViewBuilder
    private func slotTapOverlay(template: EventTemplate?, composite: UIImage) -> some View {
        if let template {
            GeometryReader { geo in
                let scaleX = geo.size.width / CGFloat(template.canvas.widthPx)
                let scaleY = geo.size.height / CGFloat(template.canvas.heightPx)

                ForEach(template.slots) { slot in
                    let rect = CGRect(
                        x: slot.x * scaleX,
                        y: slot.y * scaleY,
                        width: slot.width * scaleX,
                        height: slot.height * scaleY
                    )
                    Color.clear
                        .contentShape(Rectangle())
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .onTapGesture {
                            viewModel.retake(slotId: slot.id)
                        }
                        .accessibilityLabel("Retake \(slot.id)")
                }
            }
        }
    }
}