import Foundation

/// Template- and catalog-aware context for phrase parsing.
struct VoiceParseContext: Equatable, Sendable {
    var orderedSlotIds: [String]
    var styleAliases: [String: String]
    var complimentTags: [String]
    var setupStep: SessionSetupStep?
    var setupChoiceLabels: [String]
    var setupAliases: [String: String]
    /// When true, review/edit voice maps to per-slot edit (adjust/filters/crop), not composite “looks good”.
    var isEditingSlot: Bool = false
    /// Boomerang / GIF review — retake whole clip only.
    var isAnimatedRoundReview: Bool = false

    static let defaultComplimentTags = [
        "Fun props!",
        "Great prints!",
        "Easy to use!",
    ]

    static let empty = VoiceParseContext(
        orderedSlotIds: [],
        styleAliases: [:],
        complimentTags: defaultComplimentTags,
        setupStep: nil,
        setupChoiceLabels: [],
        setupAliases: [:],
        isEditingSlot: false
    )

    static func from(template: EventTemplate?, styles: [StyleDescriptor]) -> VoiceParseContext {
        let slots = template?.orderedSlotIds ?? []
        var aliases: [String: String] = [:]
        for style in styles where style.isAvailable {
            aliases[normalize(style.displayName)] = style.id
            switch style.id {
            case "ci-noir":
                aliases["black and white"] = style.id
                aliases["black white"] = style.id
                aliases["noir"] = style.id
            case "ci-sepia":
                aliases["sepia"] = style.id
                aliases["vintage"] = style.id
            default:
                break
            }
        }
        return VoiceParseContext(
            orderedSlotIds: slots,
            styleAliases: aliases,
            complimentTags: VoiceParseContext.defaultComplimentTags,
            setupStep: nil,
            setupChoiceLabels: [],
            setupAliases: [:],
            isEditingSlot: false
        )
    }

    static func normalize(_ text: String) -> String {
        text
            .lowercased()
            .folding(options: .diacriticInsensitive, locale: .current)
            .replacingOccurrences(of: "[^a-z0-9\\s]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}