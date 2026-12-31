import Foundation

/// Event profile referencing a compositing template and overlay assets.
struct EventConfig: Codable, Sendable, Identifiable {
    var id: String { eventId }

    let eventId: String
    let displayName: String
    /// Bundle name of the template JSON (without extension).
    let templateBundleName: String
    let galleryBaseURL: String
    /// Optional Google Reviews URL shown as QR when guest taps 5 stars.
    let googleReviewURL: String?

    static let sample = EventConfig(
        eventId: "sample-event",
        displayName: "VIVITOK Sample",
        templateBundleName: "grid_4x6_sample",
        galleryBaseURL: "https://yourdomain.com/s/",
        googleReviewURL: nil
    )

    static func from(manifest: EventManifest) -> EventConfig {
        let defaultEntry = manifest.defaultTemplate(for: manifest.enabledCaptureModes.first ?? .grid4x6)
            ?? manifest.templates.first
        let bundleName = defaultEntry.map { ($0.layoutFileName as NSString).deletingPathExtension } ?? "grid_4x6_sample"
        return EventConfig(
            eventId: manifest.eventId,
            displayName: manifest.displayName,
            templateBundleName: bundleName,
            galleryBaseURL: manifest.galleryBaseURL,
            googleReviewURL: manifest.googleReviewURL
        )
    }
}

/// Decoded layout per `docs/template_schema.json`.
struct EventTemplate: Codable, Sendable {
    let templateId: String
    let displayName: String
    let captureMode: CaptureMode?
    let canvas: Canvas
    let slots: [PhotoSlot]
    let overlay: OverlayRef

    enum CaptureMode: String, Codable, Sendable, CaseIterable {
        case single4x6 = "single_4x6"
        case strip2x6 = "strip_2x6"
        case grid4x6 = "grid_4x6"
        case boomerang = "boomerang"
        case gifLoop = "gif_loop"
    }

    struct Canvas: Codable, Sendable {
        let widthPx: Int
        let heightPx: Int
        let dpi: Int
    }

    struct PhotoSlot: Codable, Sendable, Identifiable {
        let id: String
        let x: Double
        let y: Double
        let width: Double
        let height: Double
        let rotationDegrees: Double?
        let mirrorCrop: Bool?

        var rotation: Double { rotationDegrees ?? 0 }
        var shouldMirrorCrop: Bool { mirrorCrop ?? true }
    }

    struct OverlayRef: Codable, Sendable {
        let assetPath: String
    }

    var orderedSlotIds: [String] { slots.map(\.id) }
}