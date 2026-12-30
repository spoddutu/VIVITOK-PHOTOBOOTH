import Foundation

enum EventManifestWriterError: LocalizedError {
    case encodeFailed(underlying: Error)
    case writeFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .encodeFailed(let underlying):
            return "Could not encode manifest: \(underlying.localizedDescription)"
        case .writeFailed(let underlying):
            return "Could not write manifest: \(underlying.localizedDescription)"
        }
    }
}

struct EventManifestWriter: Sendable {
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    func write(_ manifest: EventManifest, eventId: String) throws {
        let data: Data
        do {
            data = try encoder.encode(manifest)
        } catch {
            throw EventManifestWriterError.encodeFailed(underlying: error)
        }
        let url = BoothContentPaths.manifestURL(eventId: eventId)
        try ensureEventTree(eventId: eventId)
        try atomicWrite(data: data, to: url)
    }

    func writeLayout(_ layout: EventTemplate, to url: URL) throws {
        let data: Data
        do {
            data = try encoder.encode(layout)
        } catch {
            throw EventManifestWriterError.encodeFailed(underlying: error)
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try atomicWrite(data: data, to: url)
    }

    func ensureEventTree(eventId: String) throws {
        try BoothContentPaths.ensureDirectories()
        let fm = FileManager.default
        for dir in [
            BoothContentPaths.eventsURL(eventId: eventId),
            BoothContentPaths.eventTemplatesURL(eventId: eventId),
            BoothContentPaths.eventPosesURL(eventId: eventId),
            BoothContentPaths.eventStickersURL(eventId: eventId),
        ] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    private func atomicWrite(data: Data, to url: URL) throws {
        let fm = FileManager.default
        let temp = url.deletingLastPathComponent()
            .appendingPathComponent(".tmp-\(UUID().uuidString).json")
        do {
            try data.write(to: temp, options: .atomic)
            if fm.fileExists(atPath: url.path) {
                try fm.removeItem(at: url)
            }
            try fm.moveItem(at: temp, to: url)
        } catch {
            try? fm.removeItem(at: temp)
            throw EventManifestWriterError.writeFailed(underlying: error)
        }
    }
}