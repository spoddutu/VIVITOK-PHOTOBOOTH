import Foundation
import UIKit

/// Exports edited slot JPEGs + composite, enqueues uploads, and writes gallery manifest payloads.
enum SessionShareCoordinator {
    static func prepareAndEnqueue(
        eventId: String,
        sessionId: UUID,
        template: EventTemplate,
        slotImages: [String: UIImage],
        composite: UIImage,
        store: OfflineQueueStore,
        config: ObjectStorageConfig
    ) async throws {
        let exportDir = try exportDirectory(sessionId: sessionId)
        var pending: [PendingUploadRow] = []

        var slotKeys: [String: String] = [:]
        for slotId in template.orderedSlotIds {
            guard let image = slotImages[slotId] else { continue }
            let assetId = "slot-\(slotId)"
            let fileURL = exportDir.appendingPathComponent("\(assetId).jpg")
            try writeJPEG(image, to: fileURL)
            let key = SessionSharePaths.objectKey(eventId: eventId, sessionId: sessionId, assetId: assetId)
            slotKeys[slotId] = assetId
            pending.append(
                PendingUploadRow(
                    id: 0,
                    sessionId: sessionId,
                    eventId: eventId,
                    assetId: assetId,
                    objectKey: key,
                    localFilePath: fileURL.path,
                    state: .pending,
                    attempts: 0,
                    lastError: nil
                )
            )
        }

        let compositeAssetId = "composite"
        let compositeURL = exportDir.appendingPathComponent("\(compositeAssetId).jpg")
        try writeJPEG(composite, to: compositeURL)
        let compositeKey = SessionSharePaths.objectKey(eventId: eventId, sessionId: sessionId, assetId: compositeAssetId)
        pending.append(
            PendingUploadRow(
                id: 0,
                sessionId: sessionId,
                eventId: eventId,
                assetId: compositeAssetId,
                objectKey: compositeKey,
                localFilePath: compositeURL.path,
                state: .pending,
                attempts: 0,
                lastError: nil
            )
        )

        let publicBase = config.publicAssetBaseURL.isEmpty
            ? "https://your-cdn.example"
            : config.publicAssetBaseURL
        let iso = ISO8601DateFormatter().string(from: Date())
        let gallery = GalleryManifest(
            sessionId: sessionId.uuidString,
            eventId: eventId,
            compositeURL: "\(publicBase)/\(compositeKey)",
            slots: template.orderedSlotIds.compactMap { slotId in
                guard let assetId = slotKeys[slotId] else { return nil }
                let key = SessionSharePaths.objectKey(eventId: eventId, sessionId: sessionId, assetId: assetId)
                return GalleryManifest.Slot(slotId: slotId, url: "\(publicBase)/\(key)")
            },
            updatedAt: iso
        )
        let manifestData = try JSONEncoder().encode(gallery)

        let sessionManifestKey = "\(SessionSharePaths.objectKeyPrefix(eventId: eventId, sessionId: sessionId))/manifest.json"
        let sessionManifestURL = exportDir.appendingPathComponent("manifest.json")
        try manifestData.write(to: sessionManifestURL, options: .atomic)
        pending.append(
            PendingUploadRow(
                id: 0,
                sessionId: sessionId,
                eventId: eventId,
                assetId: "manifest-session",
                objectKey: sessionManifestKey,
                localFilePath: sessionManifestURL.path,
                state: .pending,
                attempts: 0,
                lastError: nil
            )
        )

        let galleryIndexKey = SessionSharePaths.galleryIndexKey(sessionId: sessionId)
        let galleryIndexURL = exportDir.appendingPathComponent("gallery-index.json")
        try manifestData.write(to: galleryIndexURL, options: .atomic)
        pending.append(
            PendingUploadRow(
                id: 0,
                sessionId: sessionId,
                eventId: eventId,
                assetId: "manifest-gallery",
                objectKey: galleryIndexKey,
                localFilePath: galleryIndexURL.path,
                state: .pending,
                attempts: 0,
                lastError: nil
            )
        )

        try await store.enqueueSessionItems(pending)
    }

    private static func exportDirectory(sessionId: UUID) throws -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("PhotoBooth/exports/\(sessionId.uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func writeJPEG(_ image: UIImage, to url: URL) throws {
        guard let data = image.jpegData(compressionQuality: 0.92) else {
            throw SessionShareError.encodingFailed
        }
        try data.write(to: url, options: .atomic)
    }
}

enum SessionShareError: LocalizedError {
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .encodingFailed: return "Could not encode session photos."
        }
    }
}