import Foundation

/// On-iPad content library paths (Application Support). Operators add templates and poses here via Files / configurator.
enum BoothContentPaths {
    static let libraryFolderName = "BoothContent"

    static var contentRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent(libraryFolderName, isDirectory: true)
    }

    static var templatesURL: URL {
        contentRoot.appendingPathComponent("templates", isDirectory: true)
    }

    static var posesURL: URL {
        contentRoot.appendingPathComponent("poses", isDirectory: true)
    }

    static var stickersURL: URL {
        contentRoot.appendingPathComponent("stickers", isDirectory: true)
    }

    static func eventStickersURL(eventId: String) -> URL {
        eventsURL(eventId: eventId).appendingPathComponent("stickers", isDirectory: true)
    }

    static func eventsURL(eventId: String) -> URL {
        contentRoot.appendingPathComponent("events/\(eventId)", isDirectory: true)
    }

    static func manifestURL(eventId: String) -> URL {
        eventsURL(eventId: eventId).appendingPathComponent("manifest.json")
    }

    static func ensureDirectories() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: templatesURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: posesURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: stickersURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: contentRoot.appendingPathComponent("events", isDirectory: true), withIntermediateDirectories: true)
    }

    static func layoutFileURL(fileName: String) -> URL {
        templatesURL.appendingPathComponent(fileName)
    }

    static func poseImageURL(fileName: String) -> URL {
        posesURL.appendingPathComponent(fileName)
    }

    /// Resolves sticker PNG: event folder first, then shared `stickers/` pool.
    static func stickerImageURL(fileName: String, eventId: String) -> URL? {
        let fm = FileManager.default
        let eventPath = eventStickersURL(eventId: eventId).appendingPathComponent(fileName)
        if fm.fileExists(atPath: eventPath.path) { return eventPath }
        let sharedPath = stickersURL.appendingPathComponent(fileName)
        if fm.fileExists(atPath: sharedPath.path) { return sharedPath }
        return nil
    }

    static func listEventIds() -> [String] {
        let eventsRoot = contentRoot.appendingPathComponent("events", isDirectory: true)
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: eventsRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return entries.compactMap { url -> String? in
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir else { return nil }
            let manifest = url.appendingPathComponent("manifest.json")
            return FileManager.default.fileExists(atPath: manifest.path) ? url.lastPathComponent : nil
        }.sorted()
    }
}