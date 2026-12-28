import SwiftUI

/// Per-slot edit screen styled like iPad Photos/Camera edit (full bleed photo + bottom tools).
struct SlotCameraStyleEditView: View {
    @Bindable var viewModel: BoothViewModel
    @State private var selectedTool: SlotEditTool = .adjust
    @State private var styleThumbnails: [String: UIImage] = [:]

    private var slotId: String? {
        if case .editingSlot(let id) = viewModel.reviewPhase { return id }
        return nil
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                photoStage
                    .frame(maxHeight: .infinity)

                toolPicker
                    .padding(.top, 8)

                toolPanel
                    .frame(height: toolPanelHeight)

                bottomSafePadding
            }
        }
        .task(id: slotId) {
            await loadStyleThumbnails()
        }
        .onChange(of: viewModel.editorSnapshot.styleId) { _, _ in
            Task { await loadStyleThumbnails() }
        }
    }

    private var toolPanelHeight: CGFloat {
        switch selectedTool {
        case .adjust: return 220
        case .filters: return 120
        case .crop: return 72
        }
    }

    private var bottomSafePadding: some View {
        Color.clear.frame(height: 8)
    }

    private var topBar: some View {
        HStack {
            Button("Cancel") {
                viewModel.cancelSlotEdit()
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)

            Spacer()

            if let seconds = viewModel.reviewSecondsRemaining {
                Text("\(seconds)s")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }

            Spacer()

            Button("Done") {
                viewModel.commitSlotEdit()
            }
            .font(.body.weight(.bold))
            .foregroundStyle(.yellow)
        }
    }

    @ViewBuilder
    private var photoStage: some View {
        if let slotId,
           let session = viewModel.captureSession,
           let raw = session.image(forSlot: slotId) {
            let preview = viewModel.slotEditPreview ?? raw
            let aspect = viewModel.slotAspectRatio(for: slotId) ?? 3 / 4

            ZStack {
                SlotCropInteractionView(
                    viewModel: viewModel,
                    preview: preview,
                    source: raw,
                    slotAspectRatio: aspect,
                    cropInteractionEnabled: selectedTool == .crop
                )
                .padding(.horizontal, 12)

                if viewModel.isRebuildingSlotPreview {
                    ProgressView()
                        .tint(.white)
                }
            }
        } else {
            ProgressView("Loading photo…")
                .tint(.white)
                .foregroundStyle(.white)
        }
    }

    private var toolPicker: some View {
        HStack(spacing: 0) {
            ForEach(SlotEditTool.allCases) { tool in
                Button {
                    selectedTool = tool
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: tool.systemImage)
                            .font(.title3.weight(.semibold))
                        Text(tool.title)
                            .font(.caption2.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundStyle(selectedTool == tool ? Color.yellow : Color.white.opacity(0.75))
                }
                .buttonStyle(.plain)
            }
        }
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 24)
    }

    @ViewBuilder
    private var toolPanel: some View {
        switch selectedTool {
        case .adjust:
            adjustPanel
        case .filters:
            filtersPanel
        case .crop:
            cropPanel
        }
    }

    private var adjustPanel: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    viewModel.autoEnhance()
                } label: {
                    Label("Auto", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(EditorSecondaryButtonStyle())

                Button {
                    viewModel.undoEditor()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(EditorSecondaryButtonStyle())
                .disabled(!viewModel.canUndoEditor)
            }
            .padding(.horizontal, 24)

            VStack(spacing: 8) {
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
            }
            .padding(.horizontal, 24)
        }
    }

    private var filtersPanel: some View {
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
    }

    private var cropPanel: some View {
        HStack {
            Text("Pinch to zoom · drag to reposition")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
            Spacer()
            Button("Reset") {
                viewModel.resetSlotCrop()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.yellow)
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
}

// MARK: - Crop interaction

struct SlotCropInteractionView: View {
    @Bindable var viewModel: BoothViewModel
    let preview: UIImage
    let source: UIImage
    let slotAspectRatio: CGFloat
    let cropInteractionEnabled: Bool

    @State private var cropAtGestureStart: EditorCropSettings = .identity
    @State private var cropUndoPushed = false

    var body: some View {
        GeometryReader { geo in
            let fitted = aspectFitRect(imageSize: preview.size, in: geo.size)

            ZStack {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    .frame(width: fitted.width, height: fitted.height)
                    .position(x: fitted.midX, y: fitted.midY)

                if cropInteractionEnabled {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color.white.opacity(0.85), lineWidth: 2)
                        .frame(
                            width: cropOverlaySize(in: fitted).width,
                            height: cropOverlaySize(in: fitted).height
                        )
                        .position(x: fitted.midX, y: fitted.midY)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(cropInteractionEnabled ? cropGestures(in: fitted) : nil)
        }
    }

    private func cropOverlaySize(in fitted: CGRect) -> CGSize {
        let containerAspect = fitted.width / max(fitted.height, 1)
        if containerAspect > slotAspectRatio {
            let h = fitted.height * 0.92
            return CGSize(width: h * slotAspectRatio, height: h)
        }
        let w = fitted.width * 0.92
        return CGSize(width: w, height: w / slotAspectRatio)
    }

    private func aspectFitRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else {
            return CGRect(origin: .zero, size: container)
        }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(
            x: (container.width - w) / 2,
            y: (container.height - h) / 2,
            width: w,
            height: h
        )
    }

    private func cropGestures(in fitted: CGRect) -> some Gesture {
        let magnification = MagnificationGesture()
            .onChanged { scale in
                beginCropInteractionIfNeeded()
                let zoom = cropAtGestureStart.zoom * Double(scale)
                viewModel.updateEditorCrop(zoom: zoom)
            }
            .onEnded { _ in
                finishCropInteraction()
            }

        let drag = DragGesture()
            .onChanged { value in
                beginCropInteractionIfNeeded()
                let nx = cropAtGestureStart.offsetX - Double(value.translation.width / max(fitted.width, 1))
                let ny = cropAtGestureStart.offsetY - Double(value.translation.height / max(fitted.height, 1))
                viewModel.updateEditorCrop(offsetX: nx, offsetY: ny)
            }
            .onEnded { _ in
                finishCropInteraction()
            }

        return SimultaneousGesture(magnification, drag)
    }

    private func beginCropInteractionIfNeeded() {
        guard !cropUndoPushed else { return }
        cropUndoPushed = true
        cropAtGestureStart = viewModel.editorSnapshot.crop
        viewModel.beginCropGesture()
    }

    private func finishCropInteraction() {
        cropUndoPushed = false
        cropAtGestureStart = viewModel.editorSnapshot.crop
    }
}