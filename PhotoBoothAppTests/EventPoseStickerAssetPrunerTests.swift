import XCTest
@testable import PhotoBoothApp

final class EventPoseStickerAssetPrunerTests: XCTestCase {
    func testPruneRemovesEventPoseAndStickerFiles() throws {
        let eventId = "pose-sticker-prune-\(UUID().uuidString)"
        let eventsRoot = BoothContentPaths.eventsURL(eventId: eventId)
        defer { try? FileManager.default.removeItem(at: eventsRoot) }

        let writer = EventManifestWriter()
        try writer.ensureEventTree(eventId: eventId)

        let posesDir = BoothContentPaths.eventPosesURL(eventId: eventId)
        let stickersDir = BoothContentPaths.eventStickersURL(eventId: eventId)
        let keptPose = posesDir.appendingPathComponent("kept.png")
        let removedPose = posesDir.appendingPathComponent("removed.png")
        let keptSticker = stickersDir.appendingPathComponent("kept.png")
        let removedSticker = stickersDir.appendingPathComponent("removed.png")
        try Data([0x01]).write(to: keptPose)
        try Data([0x02]).write(to: removedPose)
        try Data([0x03]).write(to: keptSticker)
        try Data([0x04]).write(to: removedSticker)

        let previous = EventManifest(
            eventId: eventId,
            displayName: "Test",
            galleryBaseURL: "https://example.com/s/",
            enabledCaptureModes: [.single4x6],
            templates: [],
            defaultTemplateByMode: [:],
            poses: [
                PoseDescriptor(id: "kept", imageFileName: "kept.png", displayTitle: "Kept", voiceAliases: []),
                PoseDescriptor(id: "gone", imageFileName: "removed.png", displayTitle: "Gone", voiceAliases: []),
            ],
            stickers: [
                StickerDescriptor(id: "kept", imageFileName: "kept.png", displayTitle: "Kept", voiceAliases: []),
                StickerDescriptor(id: "gone", imageFileName: "removed.png", displayTitle: "Gone", voiceAliases: []),
            ]
        )

        var draft = EventSetupDraft.from(manifest: previous)
        draft.poses.removeAll { $0.id == "gone" }
        draft.stickers.removeAll { $0.id == "gone" }

        EventPoseStickerAssetPruner().pruneAfterCatalogChange(
            eventId: eventId,
            previousManifest: previous,
            newDraft: draft
        )

        XCTAssertTrue(FileManager.default.fileExists(atPath: keptPose.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: removedPose.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: keptSticker.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: removedSticker.path))
    }
}