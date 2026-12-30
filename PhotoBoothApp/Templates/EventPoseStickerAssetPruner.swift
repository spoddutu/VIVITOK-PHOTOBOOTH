import Foundation

/// Deletes per-event pose and sticker PNGs under `events/{eventId}/poses|stickers/` when removed from the manifest on save.
struct EventPoseStickerAssetPruner: Sendable {
    func pruneAfterCatalogChange(
        eventId: String,
        previousManifest: EventManifest?,
        newDraft: EventSetupDraft
    ) {
        guard let previous = previousManifest else { return }

        let fm = FileManager.default
        pruneFiles(
            previous: previous.poses.map(\.imageFileName),
            retained: Set(newDraft.poses.map(\.imageFileName)),
            directory: BoothContentPaths.eventPosesURL(eventId: eventId),
            fm: fm
        )
        pruneFiles(
            previous: previous.stickers.map(\.imageFileName),
            retained: Set(newDraft.stickers.map(\.imageFileName)),
            directory: BoothContentPaths.eventStickersURL(eventId: eventId),
            fm: fm
        )
    }

    private func pruneFiles(
        previous: [String],
        retained: Set<String>,
        directory: URL,
        fm: FileManager
    ) {
        for fileName in previous where !retained.contains(fileName) {
            let url = directory.appendingPathComponent(fileName)
            guard fm.fileExists(atPath: url.path) else { continue }
            try? fm.removeItem(at: url)
        }
    }
}