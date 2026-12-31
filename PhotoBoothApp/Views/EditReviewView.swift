import SwiftUI

struct EditReviewView: View {
    @Bindable var viewModel: BoothViewModel

    var body: some View {
        switch viewModel.reviewPhase {
        case .composite:
            CompositeReviewView(viewModel: viewModel)
        case .editingSlot:
            SlotCameraStyleEditView(viewModel: viewModel)
        case .animatedPreview(let mode):
            AnimatedReviewView(viewModel: viewModel, mode: mode)
        }
    }
}

// MARK: - Composite review (template preview, optional per-slot edit)

private struct CompositeReviewView: View {
    @Bindable var viewModel: BoothViewModel

    private var canEditSelection: Bool {
        if let template = viewModel.template, template.slots.count == 1 {
            return true
        }
        return viewModel.selectedReviewSlotId != nil
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    ListeningStatusPill(status: viewModel.voiceSession.displayStatus)
                    Spacer()
                }
                .padding(.horizontal, 24)

                headerRow

                if let composite = viewModel.compositePreview {
                    ZStack {
                        Image(uiImage: composite)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                if let template = viewModel.template {
                                    GeometryReader { geo in
                                        ZStack {
                                            if !viewModel.isStickerDecorating {
                                                slotSelectionOverlay(
                                                    template: template,
                                                    composite: composite,
                                                    viewSize: geo.size
                                                )
                                            }
                                            if viewModel.isStickerDecorating {
                                                CompositeStickerInteractionOverlay(
                                                    viewModel: viewModel,
                                                    template: template,
                                                    viewSize: geo.size
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .shadow(radius: 12)

                        if viewModel.isRebuildingComposite {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(.black.opacity(0.25))
                                .padding(.horizontal, 16)
                            ProgressView()
                                .tint(.white)
                        }
                    }
                } else {
                    ProgressView("Building preview…")
                        .tint(.white)
                        .foregroundStyle(.white)
                }

                selectionHint

                if viewModel.isStickerDecorating {
                    CompositeStickerDecoratingView(viewModel: viewModel)
                } else {
                    actionRow
                }
            }
            .padding(.vertical, 20)
        }
    }

    private var headerRow: some View {
        HStack {
            Text("Review your photos")
                .font(.title.weight(.bold))
                .foregroundStyle(.white)
            Spacer()
            if let seconds = viewModel.reviewSecondsRemaining {
                timeoutBadge(seconds: seconds)
            }
        }
        .padding(.horizontal, 24)
    }

    @ViewBuilder
    private func timeoutBadge(seconds: Int) -> some View {
        let warn = viewModel.showsReviewTimeoutWarning
        Text("\(seconds)s")
            .font(.headline.monospacedDigit().weight(.bold))
            .foregroundStyle(warn ? Color.orange : Color.white.opacity(0.9))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background((warn ? Color.orange : Color.white).opacity(0.2), in: Capsule())
    }

    private var selectionHint: some View {
        Group {
            if viewModel.isStickerDecorating {
                Text("Tap a sticker to add it, then drag, pinch, or rotate on the layout.")
            } else if let template = viewModel.template, template.slots.count > 1 {
                if viewModel.postCaptureEditEnabled {
                    Text("Tap a photo to select it, then Edit or Retake.")
                } else {
                    Text("Tap a photo to select it, then Retake if needed, or Looks Good.")
                }
            } else if viewModel.postCaptureEditEnabled {
                Text("Edit your photo or tap Looks Good when you're ready.")
            } else {
                Text("Add stickers if you like, or tap Looks Good when you're ready.")
            }
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.7))
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
    }

    private var actionRow: some View {
        HStack(spacing: 12) {
            if let template = viewModel.template {
                Button {
                    let slotId = viewModel.selectedReviewSlotId ?? template.orderedSlotIds.first
                    if let slotId {
                        viewModel.retake(slotId: slotId)
                    }
                } label: {
                    Label("Retake", systemImage: "arrow.counterclockwise")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(EditorSecondaryButtonStyle())
                .disabled(template.slots.count > 1 && viewModel.selectedReviewSlotId == nil)
            }

            if viewModel.postCaptureEditEnabled {
                Button {
                    viewModel.beginEditingSelectedSlot()
                } label: {
                    Label("Edit", systemImage: "slider.horizontal.3")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(EditorSecondaryButtonStyle())
                .disabled(!canEditSelection)
            }

            if viewModel.stickersFeatureEnabled {
                Button {
                    viewModel.setStickerDecoratingActive(true)
                } label: {
                    Label("Stickers", systemImage: "face.smiling")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(EditorSecondaryButtonStyle())
            }

            Button {
                viewModel.looksGood()
            } label: {
                Text("Looks Good")
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(EditorPrimaryButtonStyle())
            .disabled(viewModel.compositePreview == nil)
        }
        .padding(.horizontal, 24)
    }

    private func slotSelectionOverlay(template: EventTemplate, composite: UIImage, viewSize: CGSize) -> some View {
        let scaleX = viewSize.width / CGFloat(template.canvas.widthPx)
        let scaleY = viewSize.height / CGFloat(template.canvas.heightPx)

        return ForEach(template.slots) { slot in
                    let rect = CGRect(
                        x: slot.x * scaleX,
                        y: slot.y * scaleY,
                        width: slot.width * scaleX,
                        height: slot.height * scaleY
                    )
                    let selected = viewModel.selectedReviewSlotId == slot.id
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(selected ? Color.yellow : Color.clear, lineWidth: 3)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .overlay {
                            Color.clear
                                .contentShape(Rectangle())
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)
                                .onTapGesture {
                                    viewModel.selectReviewSlot(slot.id)
                                }
                                .accessibilityLabel("Select photo \(slot.id)")
                        }
                }
    }
}

// MARK: - Shared editor styles

struct StylePillButton: View {
    let style: StyleDescriptor
    let thumbnail: UIImage?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color.white.opacity(0.15)
                        ProgressView().tint(.white)
                    }
                }
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(isSelected ? Color.yellow : Color.white.opacity(0.25), lineWidth: isSelected ? 3 : 1)
                }
                .opacity(style.isAvailable ? 1 : 0.45)

                Text(style.displayName)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .disabled(!style.isAvailable && !style.isCloud)
    }
}

struct EditorSliderRow: View {
    let title: String
    let value: Double
    var range: ClosedRange<Double> = -1 ... 1
    let onEditingChanged: (Bool) -> Void
    let onChange: (Double) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 88, alignment: .leading)
            Slider(
                value: Binding(
                    get: { value },
                    set: { onChange($0) }
                ),
                in: range,
                onEditingChanged: onEditingChanged
            )
            .tint(.yellow)
        }
    }
}

struct EditorPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
            .background(.white.opacity(configuration.isPressed ? 0.85 : 1), in: Capsule())
    }
}

struct EditorSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(Color.white.opacity(configuration.isPressed ? 0.12 : 0.18), in: Capsule())
    }
}