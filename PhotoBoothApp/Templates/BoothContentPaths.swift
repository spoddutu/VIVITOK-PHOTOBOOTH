import Foundation

/// On-iPad content library under Documents (visible in Files → On My iPad → VIVITOK Booth).
enum BoothContentPaths {
    static let libraryFolderName = "BoothContent"

    private static let legacyMigrationDefaultsKey = "boothContent.didMigrateFromApplicationSupport"

    static var contentRoot: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent(libraryFolderName, isDirectory: true)
    }

    /// Human-readable path for operators (Files app).
    static var filesAppBoothContentHint: String {
        "Files → On My iPad → VIVITOK Booth → \(libraryFolderName)"
    }

    private static var legacyContentRoot: URL {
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

    static func eventTemplatesURL(eventId: String) -> URL {
        eventsURL(eventId: eventId).appendingPathComponent("templates", isDirectory: true)
    }

    static func eventPosesURL(eventId: String) -> URL {
        eventsURL(eventId: eventId).appendingPathComponent("poses", isDirectory: true)
    }

    static func eventsURL(eventId: String) -> URL {
        contentRoot.appendingPathComponent("events/\(eventId)", isDirectory: true)
    }

    static func manifestURL(eventId: String) -> URL {
        eventsURL(eventId: eventId).appendingPathComponent("manifest.json")
    }

    /// Creates `Documents/BoothContent` and one-time migrates from legacy Application Support.
    static func prepareLibraryAtLaunch() {
        let fm = FileManager.default
        let legacy = legacyContentRoot
        let documents = contentRoot

        if !fm.fileExists(atPath: documents.path), fm.fileExists(atPath: legacy.path) {
            try? fm.moveItem(at: legacy, to: documents)
        } else if !UserDefaults.standard.bool(forKey: legacyMigrationDefaultsKey),
                  fm.fileExists(atPath: legacy.path) {
            try? mergeContents(from: legacy, into: documents)
            UserDefaults.standard.set(true, forKey: legacyMigrationDefaultsKey)
        }

        try? ensureDirectories()
    }

    static func ensureDirectories() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: templatesURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: posesURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: stickersURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: contentRoot.appendingPathComponent("events", isDirectory: true), withIntermediateDirectories: true)
    }

    /// Resolves layout JSON: `events/{eventId}/templates/` first, then shared `templates/`.
    static func layoutFileURL(fileName: String, eventId: String) -> URL? {
        let fm = FileManager.default
        let eventPath = eventTemplatesURL(eventId: eventId).appendingPathComponent(fileName)
        if fm.fileExists(atPath: eventPath.path) { return eventPath }
        let sharedPath = templatesURL.appendingPathComponent(fileName)
        if fm.fileExists(atPath: sharedPath.path) { return sharedPath }
        return nil
    }

    /// Resolves pose image: `events/{eventId}/poses/` first, then shared `poses/`.
    static func poseImageURL(fileName: String, eventId: String) -> URL? {
        let fm = FileManager.default
        let eventPath = eventPosesURL(eventId: eventId).appendingPathComponent(fileName)
        if fm.fileExists(atPath: eventPath.path) { return eventPath }
        let sharedPath = posesURL.appendingPathComponent(fileName)
        if fm.fileExists(atPath: sharedPath.path) { return sharedPath }
        return nil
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

    static func eventFolderExists(eventId: String) -> Bool {
        FileManager.default.fileExists(atPath: eventsURL(eventId: eventId).path)
    }

    static func manifestExists(eventId: String) -> Bool {
        FileManager.default.fileExists(atPath: manifestURL(eventId: eventId).path)
    }

    /// Layout JSON files in shared `templates/` and `events/{eventId}/templates/` (event names first).
    static func listLayoutJSONFileNames(eventId: String) -> [String] {
        let fm = FileManager.default
        var names = Set<String>()

        func collect(from directory: URL) {
            guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
                return
            }
            for url in items where url.pathExtension.lowercased() == "json" {
                names.insert(url.lastPathComponent)
            }
        }

        collect(from: eventTemplatesURL(eventId: eventId))
        collect(from: templatesURL)
        return names.sorted()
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

    private static func mergeContents(from source: URL, into destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        guard let items = try? fm.contentsOfDirectory(
            at: source,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        for item in items {
            let dest = destination.appendingPathComponent(item.lastPathComponent)
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if fm.fileExists(atPath: dest.path) {
                if isDir {
                    try mergeContents(from: item, into: dest)
                }
                continue
            }
            try fm.copyItem(at: item, to: dest)
        }
    }
}