import Foundation
import UniformTypeIdentifiers

enum EventAssetImporterError: LocalizedError {
    case copyFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .copyFailed(let underlying):
            return "Import failed: \(underlying.localizedDescription)"
        }
    }
}

enum EventAssetKind: Sendable {
    case overlay
    case pose
    case sticker
}

/// Copies operator-selected files into the per-event content library.
struct EventAssetImporter: Sendable {
    func importFile(
        from source: URL,
        eventId: String,
        kind: EventAssetKind,
        preferredFileName: String? = nil
    ) throws -> String {
        let fileName = preferredFileName ?? sanitizedPNGName(from: source)
        let destDir = destinationDirectory(eventId: eventId, kind: kind)
        let dest = destDir.appendingPathComponent(fileName)
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        let fm = FileManager.default
        if fm.fileExists(atPath: dest.path) {
            try fm.removeItem(at: dest)
        }
        do {
            try fm.copyItem(at: source, to: dest)
        } catch {
            throw EventAssetImporterError.copyFailed(underlying: error)
        }
        return fileName
    }

    func importData(
        _ data: Data,
        eventId: String,
        kind: EventAssetKind,
        fileName: String
    ) throws -> String {
        let safe = sanitizedFileName(fileName, defaultExtension: "png")
        let dest = destinationDirectory(eventId: eventId, kind: kind).appendingPathComponent(safe)
        try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: dest, options: .atomic)
        return safe
    }

    func destinationDirectory(eventId: String, kind: EventAssetKind) -> URL {
        switch kind {
        case .overlay:
            return BoothContentPaths.eventTemplatesURL(eventId: eventId)
        case .pose:
            return BoothContentPaths.eventPosesURL(eventId: eventId)
        case .sticker:
            return BoothContentPaths.eventStickersURL(eventId: eventId)
        }
    }

    func sanitizedPNGName(from url: URL) -> String {
        let base = url.deletingPathExtension().lastPathComponent
        return sanitizedFileName(base, defaultExtension: url.pathExtension.isEmpty ? "png" : url.pathExtension)
    }

    func sanitizedFileName(_ base: String, defaultExtension: String) -> String {
        let slug = EventSetupSlug.sanitizeFileComponent(base)
        let ext = defaultExtension.lowercased().hasPrefix(".") ? String(defaultExtension.dropFirst()) : defaultExtension
        let validExt = ext.isEmpty ? "png" : ext
        return "\(slug).\(validExt)"
    }

    static var pngContentTypes: [UTType] { [.png, .image] }
}