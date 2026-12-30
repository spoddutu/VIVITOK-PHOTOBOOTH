import Foundation

/// Bundled slot geometry for wizard-generated layout JSON (requirements §2.D).
enum LayoutPreset: String, CaseIterable, Sendable, Identifiable {
    case singleOneSlot
    case singleTwoSlots
    case gridFour
    case stripDual

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .singleOneSlot: return "1 photo slot"
        case .singleTwoSlots: return "2 photo slots"
        case .gridFour: return "4-photo grid"
        case .stripDual: return "2×6 dual strip (6 slots)"
        }
    }

    var captureMode: EventTemplate.CaptureMode {
        switch self {
        case .singleOneSlot, .singleTwoSlots: return .single4x6
        case .gridFour: return .grid4x6
        case .stripDual: return .strip2x6
        }
    }

    static func presets(for mode: EventTemplate.CaptureMode) -> [LayoutPreset] {
        allCases.filter { $0.captureMode == mode }
    }

    /// Bundled JSON resource basename (no extension).
    private var bundledResourceName: String {
        switch self {
        case .singleOneSlot: return "single_4x6_sample"
        case .singleTwoSlots: return "single_4x6_template2"
        case .gridFour: return "grid_4x6_sample"
        case .stripDual: return "strip_2x6_preset"
        }
    }

    func loadReferenceTemplate(bundle: Bundle = .main) throws -> EventTemplate {
        let loader = TemplateLoader()
        return try loader.loadTemplate(named: bundledResourceName, bundle: bundle)
    }

    func makeLayout(
        templateId: String,
        displayName: String,
        overlayFileName: String,
        bundle: Bundle = .main
    ) throws -> EventTemplate {
        let reference = try loadReferenceTemplate(bundle: bundle)
        return EventTemplate(
            templateId: templateId,
            displayName: displayName,
            captureMode: captureMode,
            canvas: reference.canvas,
            slots: reference.slots,
            overlay: EventTemplate.OverlayRef(assetPath: overlayFileName)
        )
    }
}

enum EventSetupSlug {
    static func isValidEventId(_ value: String) -> Bool {
        guard !value.isEmpty else { return false }
        return value.range(of: "^[a-z0-9][a-z0-9-]*$", options: .regularExpression) != nil
    }

    static func sanitizeFileComponent(_ value: String) -> String {
        let lowered = value.lowercased()
        var out = ""
        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                out.unicodeScalars.append(scalar)
            } else if scalar == "-" || scalar == "_" {
                out.append("_")
            }
        }
        if out.isEmpty { return "asset" }
        return out
    }

    /// `single_4x6_birthday` style basename from catalog id or user slug.
    static func layoutBaseName(captureMode: EventTemplate.CaptureMode, variantSlug: String) -> String {
        "\(captureMode.rawValue)_\(sanitizeFileComponent(variantSlug))"
    }
}