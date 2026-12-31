import Foundation

/// Guest review flow: composite template preview vs per-slot Camera-style edit.
enum EditReviewPhase: Equatable, Sendable {
    case composite
    case editingSlot(slotId: String)
    case animatedPreview(EventTemplate.CaptureMode)
}

enum SlotEditTool: String, CaseIterable, Identifiable, Sendable {
    case adjust
    case filters
    case crop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .adjust: return "Adjust"
        case .filters: return "Filters"
        case .crop: return "Crop"
        }
    }

    var systemImage: String {
        switch self {
        case .adjust: return "slider.horizontal.3"
        case .filters: return "camera.filters"
        case .crop: return "crop"
        }
    }
}