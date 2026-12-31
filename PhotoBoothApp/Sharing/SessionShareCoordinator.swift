import Foundation
import UIKit

enum SessionShareRoundPayload: Sendable {
    case layout(
        roundId: UUID,
        label: String,
        template: EventTemplate,
        slotImages: [String: UIImage],
        composite: UIImage
    )
    case animated(
        roundId: UUID,
        label: String,
        captureMode: EventTemplate.CaptureMode,
        mediaFileURL: URL,
        poster: UIImage
    )
}

/// Exports session assets, enqueues uploads, and writes gallery manifest payloads.
enum SessionShareCoordinator {
    static func prepareAndEnqueue(
        eventId: String,
        sessionId: UUID,
        rounds: [SessionShareRoundPayload],
        store: OfflineQueueStore,
        config: ObjectStorageConfig
    ) async throws {
        guard !rounds.isEmpty else { return }

        let exportDir = try exportDirectory(sessionId: sessionId)
        var pending: [PendingUploadRow] = []
        let publicBase = config.publicAssetBaseURL.isEmpty
            ? "https://your-cdn.example"
            : config.publicAssetBaseURL

        var galleryRounds: [GalleryManifest.Round] = []
        var legacySlots: [GalleryManifest.Slot] = []
        var latestCompositeURL = ""

        for (index, round) in rounds.enumerated() {
            switch round {
            case .layout(let roundId, let label, let template, let slotImages, let composite):
                let prefix = roundId.uuidString
                var slotKeys: [String: String] = [:]

                for slotId in template.orderedSlotIds {
                    guard let image = slotImages[slotId] else { continue }
                    let assetId = "round-\(prefix)/slot-\(slotId)"
                    let fileURL = exportDir.appendingPathComponent("\(assetId).jpg")
                    try writeJPEG(image, to: fileURL)
                    let key = SessionSharePaths.objectKey(eventId: eventId, sessionId: sessionId, assetId: assetId)
                    slotKeys[slotId] = assetId
                    pending.append(pendingRow(eventId: eventId, sessionId: sessionId, assetId: assetId, key: key, path: fileURL.path))
                }

                let compositeAssetId = "round-\(prefix)/composite"
                let compositeURL = exportDir.appendingPathComponent("\(compositeAssetId).jpg")
                try writeJPEG(composite, to: compositeURL)
                let compositeKey = SessionSharePaths.objectKey(
                    eventId: eventId,
                    sessionId: sessionId,
                    assetId: compositeAssetId
                )
                pending.append(
                    pendingRow(
                        eventId: eventId,
                        sessionId: sessionId,
                        assetId: compositeAssetId,
                        key: compositeKey,
                        path: compositeURL.path
                    )
                )

                let compositePublicURL = "\(publicBase)/\(compositeKey)"
                latestCompositeURL = compositePublicURL

                let roundSlots = template.orderedSlotIds.compactMap { slotId -> GalleryManifest.Slot? in
                    guard let assetId = slotKeys[slotId] else { return nil }
                    let key = SessionSharePaths.objectKey(eventId: eventId, sessionId: sessionId, assetId: assetId)
                    return GalleryManifest.Slot(slotId: slotId, url: "\(publicBase)/\(key)")
                }
                galleryRounds.append(
                    GalleryManifest.Round(
                        roundId: prefix,
                        label: label,
                        compositeURL: compositePublicURL,
                        slots: roundSlots
                    )
                )

                if index == rounds.count - 1 {
                    legacySlots = roundSlots
                }

            case .animated(let roundId, let label, let captureMode, let mediaFileURL, let poster):
                let prefix = roundId.uuidString
                let ext = captureMode == .gifLoop ? "gif" : "mp4"
                let animationAssetId = "round-\(prefix)/animation"
                let animationExportURL = exportDir.appendingPathComponent("\(animationAssetId).\(ext)")
                try copyFile(from: mediaFileURL, to: animationExportURL)
                let animationKey = SessionSharePaths.objectKey(
                    eventId: eventId,
                    sessionId: sessionId,
                    assetId: animationAssetId,
                    fileExtension: ext
                )
                pending.append(
                    pendingRow(
                        eventId: eventId,
                        sessionId: sessionId,
                        assetId: animationAssetId,
                        key: animationKey,
                        path: animationExportURL.path
                    )
                )

                let posterAssetId = "round-\(prefix)/poster"
                let posterURL = exportDir.appendingPathComponent("\(posterAssetId).jpg")
                try writeJPEG(poster, to: posterURL)
                let posterKey = SessionSharePaths.objectKey(
                    eventId: eventId,
                    sessionId: sessionId,
                    assetId: posterAssetId
                )
                pending.append(
                    pendingRow(
                        eventId: eventId,
                        sessionId: sessionId,
                        assetId: posterAssetId,
                        key: posterKey,
                        path: posterURL.path
                    )
                )

                let posterPublic = "\(publicBase)/\(posterKey)"
                let animationPublic = "\(publicBase)/\(animationKey)"
                latestCompositeURL = posterPublic

                galleryRounds.append(
                    GalleryManifest.Round(
                        roundId: prefix,
                        label: label,
                        compositeURL: posterPublic,
                        slots: [],
                        animationURL: animationPublic,
                        animationKind: captureMode == .gifLoop ? "gif" : "mp4"
                    )
                )
            }
        }

        let iso = ISO8601DateFormatter().string(from: Date())
        let gallery = GalleryManifest(
            sessionId: sessionId.uuidString,
            eventId: eventId,
            compositeURL: latestCompositeURL,
            slots: rounds.count == 1 ? legacySlots : [],
            rounds: galleryRounds,
            updatedAt: iso
        )
        let manifestData = try JSONEncoder().encode(gallery)

        let sessionManifestKey = "\(SessionSharePaths.objectKeyPrefix(eventId: eventId, sessionId: sessionId))/manifest.json"
        let sessionManifestURL = exportDir.appendingPathComponent("manifest.json")
        try manifestData.write(to: sessionManifestURL, options: .atomic)
        pending.append(
            pendingRow(
                eventId: eventId,
                sessionId: sessionId,
                assetId: "manifest-session",
                key: sessionManifestKey,
                path: sessionManifestURL.path
            )
        )

        let galleryIndexKey = SessionSharePaths.galleryIndexKey(sessionId: sessionId)
        let galleryIndexURL = exportDir.appendingPathComponent("gallery-index.json")
        try manifestData.write(to: galleryIndexURL, options: .atomic)
        pending.append(
            pendingRow(
                eventId: eventId,
                sessionId: sessionId,
                assetId: "manifest-gallery",
                key: galleryIndexKey,
                path: galleryIndexURL.path
            )
        )

        try await store.enqueueSessionItems(pending)
    }

    private static func copyFile(from source: URL, to destination: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }

    private static func pendingRow(
        eventId: String,
        sessionId: UUID,
        assetId: String,
        key: String,
        path: String
    ) -> PendingUploadRow {
        PendingUploadRow(
            id: 0,
            sessionId: sessionId,
            eventId: eventId,
            assetId: assetId,
            objectKey: key,
            localFilePath: path,
            state: .pending,
            attempts: 0,
            lastError: nil
        )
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
