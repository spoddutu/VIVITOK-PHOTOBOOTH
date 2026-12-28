import SwiftUI

/// Sticker tray + canvas interaction for full-composite decoration in `reviewEdit`.
struct CompositeStickerDecoratingView: View {
    @Bindable var viewModel: BoothViewModel

    var body: some View {
        VStack(spacing: 10) {
            stickerToolbar
            stickerTray
        }
        .padding(.horizontal, 16)
    }

    private var stickerToolbar: some View {
        HStack(spacing: 12) {
            Button {
                viewModel.undoStickerChange()
            } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(EditorSecondaryButtonStyle())
            .disabled(!viewModel.canUndoStickers)

            Button(role: .destructive) {
                viewModel.removeSelectedSticker()
            } label: {
                Label("Remove", systemImage: "trash")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(EditorSecondaryButtonStyle())
            .disabled(viewModel.selectedStickerInstanceId == nil)

            Spacer()

            Text("\(viewModel.roundStickerPlacements.count)/\(viewModel.effectiveMaxStickersPerRound)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.white.opacity(0.7))

            Button("Done") {
                viewModel.setStickerDecoratingActive(false)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.yellow)
        }
    }

    private var stickerTray: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(viewModel.availableStickers) { sticker in
                    Button {
                        viewModel.addSticker(catalogId: sticker.id)
                    } label: {
                        VStack(spacing: 6) {
                            stickerThumb(sticker)
                                .frame(width: 64, height: 64)
                                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                            Text(sticker.displayTitle)
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                                .foregroundStyle(.white)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.canAddMoreStickers)
                    .opacity(viewModel.canAddMoreStickers ? 1 : 0.45)
                }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func stickerThumb(_ sticker: StickerDescriptor) -> some View {
        if let image = viewModel.stickerThumbnail(for: sticker) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(6)
        } else {
            Image(systemName: "sparkles")
                .foregroundStyle(.white.opacity(0.5))
        }
    }
}

/// Drag / pinch / rotate targets mapped to template canvas coordinates.
struct CompositeStickerInteractionOverlay: View {
    @Bindable var viewModel: BoothViewModel
    let template: EventTemplate
    let viewSize: CGSize

    private var scaleX: CGFloat { viewSize.width / CGFloat(template.canvas.widthPx) }
    private var scaleY: CGFloat { viewSize.height / CGFloat(template.canvas.heightPx) }

    var body: some View {
        ForEach(viewModel.roundStickerPlacements) { placement in
            if let descriptor = viewModel.activeManifest.stickerCatalogEntry(id: placement.catalogId),
               let image = viewModel.stickerThumbnail(for: descriptor) {
                let metrics = stickerMetrics(image: image, descriptor: descriptor, placement: placement)
                let selected = viewModel.selectedStickerInstanceId == placement.instanceId

                StickerHandleView(
                    instanceId: placement.instanceId,
                    image: image,
                    width: metrics.viewWidth,
                    height: metrics.viewHeight,
                    canvasScaleX: scaleX,
                    canvasScaleY: scaleY,
                    placementProvider: {
                        viewModel.roundStickerPlacements.first { $0.instanceId == placement.instanceId }
                    },
                    isSelected: selected,
                    onSelect: {
                        viewModel.selectStickerInstance(placement.instanceId)
                    },
                    onTransformBegan: {
                        viewModel.beginStickerTransform(instanceId: placement.instanceId)
                    },
                    onPlacementChanged: { centerX, centerY, scale, rotation in
                        viewModel.updateStickerPlacement(
                            instanceId: placement.instanceId,
                            centerX: centerX,
                            centerY: centerY,
                            scale: scale,
                            rotationDegrees: rotation
                        )
                    },
                    onTransformEnded: {
                        viewModel.commitStickerPlacementChange(instanceId: placement.instanceId)
                    }
                )
                .position(x: placement.centerX * scaleX, y: placement.centerY * scaleY)
                .allowsHitTesting(viewModel.isStickerDecorating)
            }
        }
    }

    private func stickerMetrics(image: UIImage, descriptor: StickerDescriptor, placement: StickerPlacement) -> (viewWidth: CGFloat, viewHeight: CGFloat) {
        let nativeW = image.size.width
        let nativeH = image.size.height
        let canvasW = nativeW * descriptor.resolvedDefaultScale * placement.scale
        let canvasH = nativeH * descriptor.resolvedDefaultScale * placement.scale
        return (canvasW * scaleX, canvasH * scaleY)
    }
}

private struct StickerHandleView: View {
    let instanceId: UUID
    let image: UIImage
    let width: CGFloat
    let height: CGFloat
    let canvasScaleX: CGFloat
    let canvasScaleY: CGFloat
    let placementProvider: () -> StickerPlacement?
    let isSelected: Bool
    let onSelect: () -> Void
    let onTransformBegan: () -> Void
    let onPlacementChanged: (CGFloat?, CGFloat?, CGFloat?, CGFloat?) -> Void
    let onTransformEnded: () -> Void

    @State private var dragStartCenter: CGPoint?
    @State private var pinchStartScale: CGFloat?
    @State private var rotateStartDegrees: CGFloat?

    private var rotationDegrees: CGFloat {
        placementProvider()?.rotationDegrees ?? 0
    }

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .frame(width: width, height: height)
            .rotationEffect(.degrees(rotationDegrees))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isSelected ? Color.yellow : Color.clear, lineWidth: 2)
            }
            .contentShape(Rectangle())
            .gesture(dragGesture)
            .simultaneousGesture(magnifyGesture)
            .simultaneousGesture(rotateGesture)
            .onTapGesture { onSelect() }
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard let placement = placementProvider() else { return }
                if dragStartCenter == nil {
                    onTransformBegan()
                    dragStartCenter = CGPoint(x: placement.centerX, y: placement.centerY)
                }
                guard let origin = dragStartCenter else { return }
                let cx = origin.x + value.translation.width / canvasScaleX
                let cy = origin.y + value.translation.height / canvasScaleY
                onPlacementChanged(cx, cy, nil, nil)
            }
            .onEnded { _ in
                dragStartCenter = nil
                onTransformEnded()
            }
    }

    private var magnifyGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                guard let placement = placementProvider() else { return }
                if pinchStartScale == nil {
                    onTransformBegan()
                    pinchStartScale = placement.scale
                }
                guard let base = pinchStartScale else { return }
                onPlacementChanged(nil, nil, base * value, nil)
            }
            .onEnded { _ in
                pinchStartScale = nil
                onTransformEnded()
            }
    }

    private var rotateGesture: some Gesture {
        RotationGesture()
            .onChanged { angle in
                guard let placement = placementProvider() else { return }
                if rotateStartDegrees == nil {
                    onTransformBegan()
                    rotateStartDegrees = placement.rotationDegrees
                }
                guard let base = rotateStartDegrees else { return }
                onPlacementChanged(nil, nil, nil, base + angle.degrees)
            }
            .onEnded { _ in
                rotateStartDegrees = nil
                onTransformEnded()
            }
    }
}