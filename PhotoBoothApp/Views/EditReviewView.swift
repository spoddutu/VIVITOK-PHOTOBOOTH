import SwiftUI

struct EditReviewView: View {
    @Bindable var viewModel: BoothViewModel
    @State private var styleThumbnails: [String: UIImage] = [:]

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
                                slotTapOverlay(template: viewModel.template, composite: composite)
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

                Text("Tap any photo area to retake that shot")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))

                stylePillStrip

                adjustmentControls

                actionRow
            }
            .padding(.vertical, 20)
        }
        .task(id: viewModel.captureSession?.sessionId) {
            await loadStyleThumbnails()
        }
        .onChange(of: viewModel.editorSnapshot.styleId) { _, _ in
            Task { await loadStyleThumbnails() }
        }
    }

    private var headerRow: some View {
        HStack {
            Text("Edit your photos")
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
            .accessibilityLabel(warn ? "Review ending in \(seconds) seconds" : "\(seconds) seconds remaining")
    }

    private var stylePillStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(viewModel.availableStyles) { style in
                    StylePillButton(
                        style: style,
                        thumbnail: styleThumbnails[style.id],
                        isSelected: viewModel.editorSnapshot.styleId == style.id
                    ) {
                        viewModel.selectStyle(id: style.id)
                    }
                }
            }
            .padding(.horizontal, 24)
        }
        .frame(height: 104)
    }

    private var adjustmentControls: some View {
        VStack(spacing: 10) {
            EditorSliderRow(
                title: "Brightness",
                value: viewModel.editorSnapshot.adjustments.brightness,
                onEditingChanged: { editing in
                    viewModel.isEditorSliderDragging = editing
                    if editing { viewModel.beginEditorAdjustmentDrag() }
                },
                onChange: { viewModel.updateEditorAdjustment(\.brightness, value: $0) }
            )
            EditorSliderRow(
                title: "Exposure",
                value: viewModel.editorSnapshot.adjustments.exposure,
                onEditingChanged: { editing in
                    viewModel.isEditorSliderDragging = editing
                    if editing { viewModel.beginEditorAdjustmentDrag() }
                },
                onChange: { viewModel.updateEditorAdjustment(\.exposure, value: $0) }
            )
            EditorSliderRow(
                title: "Contrast",
                value: viewModel.editorSnapshot.adjustments.contrast,
                onEditingChanged: { editing in
                    viewModel.isEditorSliderDragging = editing
                    if editing { viewModel.beginEditorAdjustmentDrag() }
                },
                onChange: { viewModel.updateEditorAdjustment(\.contrast, value: $0) }
            )
            EditorSliderRow(
                title: "Warmth",
                value: viewModel.editorSnapshot.adjustments.warmth,
                onEditingChanged: { editing in
                    viewModel.isEditorSliderDragging = editing
                    if editing { viewModel.beginEditorAdjustmentDrag() }
                },
                onChange: { viewModel.updateEditorAdjustment(\.warmth, value: $0) }
            )
            EditorSliderRow(
                title: "Vignette",
                value: viewModel.editorSnapshot.adjustments.vignette,
                range: 0 ... 1,
                onEditingChanged: { editing in
                    viewModel.isEditorSliderDragging = editing
                    if editing { viewModel.beginEditorAdjustmentDrag() }
                },
                onChange: { viewModel.updateEditorAdjustment(\.vignette, value: $0) }
            )
        }
        .padding(.horizontal, 24)
    }

    private var actionRow: some View {
        HStack(spacing: 16) {
            Button {
                viewModel.autoEnhance()
            } label: {
                Label("Auto", systemImage: "wand.and.stars")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(EditorSecondaryButtonStyle())

            Button {
                viewModel.undoEditor()
            } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(EditorSecondaryButtonStyle())
            .disabled(!viewModel.canUndoEditor)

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

    private func loadStyleThumbnails() async {
        var loaded: [String: UIImage] = [:]
        for style in viewModel.availableStyles {
            if let thumb = await viewModel.thumbnailForStyle(style) {
                loaded[style.id] = thumb
            }
        }
        styleThumbnails = loaded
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

// MARK: - Controls

private struct StylePillButton: View {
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
        .accessibilityHint(style.isAvailable ? style.displayName : "Coming soon")
    }
}

private struct EditorSliderRow: View {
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

private struct EditorPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.22))
            .background(.white.opacity(configuration.isPressed ? 0.85 : 1), in: Capsule())
    }
}

private struct EditorSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(Color.white.opacity(configuration.isPressed ? 0.12 : 0.18), in: Capsule())
    }
}