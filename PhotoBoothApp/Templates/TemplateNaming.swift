import Foundation

/// Layout file and `templateId` must use `{captureMode}_` prefix (requirements §2.D).
enum TemplateNaming: Sendable {
    struct ValidationMessage: Sendable, Equatable {
        enum Severity: Sendable, Equatable {
            case error
            case warning
        }

        let severity: Severity
        let message: String
    }

    static func requiredFileNamePrefix(for mode: EventTemplate.CaptureMode) -> String {
        "\(mode.rawValue)_"
    }

    static func requiredTemplateIdPrefix(for mode: EventTemplate.CaptureMode) -> String {
        "\(mode.rawValue)_"
    }

    /// Infers capture mode from `single_4x6_variant.json` style names.
    static func captureMode(fromLayoutFileName fileName: String) -> EventTemplate.CaptureMode? {
        let base = (fileName as NSString).deletingPathExtension
        let rawValues = EventTemplate.CaptureMode.allCases.map(\.rawValue).sorted { $0.count > $1.count }
        for raw in rawValues {
            let prefix = "\(raw)_"
            if base.hasPrefix(prefix) {
                return EventTemplate.CaptureMode(rawValue: raw)
            }
        }
        return nil
    }

    static func validate(
        entry: TemplateCatalogEntry,
        layout: EventTemplate?
    ) -> [ValidationMessage] {
        var messages: [ValidationMessage] = []
        let mode = entry.captureMode
        let filePrefix = requiredFileNamePrefix(for: mode)

        if !entry.layoutFileName.lowercased().hasSuffix(".json") {
            messages.append(
                ValidationMessage(
                    severity: .error,
                    message: "Template \(entry.id): layoutFileName must end with .json."
                )
            )
        }

        if !entry.layoutFileName.hasPrefix(filePrefix) {
            messages.append(
                ValidationMessage(
                    severity: .error,
                    message: "Template \(entry.id): layoutFileName \"\(entry.layoutFileName)\" must start with \"\(filePrefix)\"."
                )
            )
        }

        if let inferred = captureMode(fromLayoutFileName: entry.layoutFileName), inferred != mode {
            messages.append(
                ValidationMessage(
                    severity: .error,
                    message: "Template \(entry.id): filename implies \(inferred.rawValue) but catalog captureMode is \(mode.rawValue)."
                )
            )
        }

        guard let layout else { return messages }

        guard let layoutMode = layout.captureMode else {
            messages.append(
                ValidationMessage(
                    severity: .error,
                    message: "Template \(entry.id): layout JSON is missing captureMode."
                )
            )
            return messages
        }

        if layoutMode != mode {
            messages.append(
                ValidationMessage(
                    severity: .error,
                    message: "Template \(entry.id): layout captureMode \(layoutMode.rawValue) does not match catalog \(mode.rawValue)."
                )
            )
        }

        let idPrefix = requiredTemplateIdPrefix(for: mode)
        if !layout.templateId.hasPrefix(idPrefix) {
            messages.append(
                ValidationMessage(
                    severity: .error,
                    message: "Template \(entry.id): templateId \"\(layout.templateId)\" must start with \"\(idPrefix)\"."
                )
            )
        }

        return messages
    }
}