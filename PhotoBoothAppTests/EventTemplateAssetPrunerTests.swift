import XCTest
@testable import PhotoBoothApp

final class EventTemplateAssetPrunerTests: XCTestCase {
    func testPruneRemovesEventLayoutAndOverlayNotSharedLayout() throws {
        let eventId = "prune-test-\(UUID().uuidString)"
        let eventsRoot = BoothContentPaths.eventsURL(eventId: eventId)
        defer {
            try? FileManager.default.removeItem(at: eventsRoot)
            let sharedProbe = BoothContentPaths.templatesURL.appendingPathComponent("shared_probe_layout.json")
            try? FileManager.default.removeItem(at: sharedProbe)
        }

        let writer = EventManifestWriter()
        try writer.ensureEventTree(eventId: eventId)
        try BoothContentPaths.ensureDirectories()

        let sharedLayout = try LayoutPreset.singleOneSlot.makeLayout(
            templateId: "shared_probe",
            displayName: "Shared",
            overlayFileName: "shared_overlay.png"
        )
        let sharedURL = BoothContentPaths.templatesURL.appendingPathComponent("shared_probe_layout.json")
        try writer.writeLayout(sharedLayout, to: sharedURL)

        let removedLayout = try LayoutPreset.singleOneSlot.makeLayout(
            templateId: "removed_frame",
            displayName: "Removed",
            overlayFileName: "removed_overlay.png"
        )
        let eventTemplates = BoothContentPaths.eventTemplatesURL(eventId: eventId)
        let removedLayoutURL = eventTemplates.appendingPathComponent("single_4x6_removed_frame.json")
        try writer.writeLayout(removedLayout, to: removedLayoutURL)
        let removedOverlayURL = eventTemplates.appendingPathComponent("removed_overlay.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: removedOverlayURL)

        let keptLayout = try LayoutPreset.singleOneSlot.makeLayout(
            templateId: "kept_frame",
            displayName: "Kept",
            overlayFileName: "kept_overlay.png"
        )
        let keptLayoutURL = eventTemplates.appendingPathComponent("single_4x6_kept_frame.json")
        try writer.writeLayout(keptLayout, to: keptLayoutURL)
        let keptOverlayURL = eventTemplates.appendingPathComponent("kept_overlay.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: keptOverlayURL)

        let previous = EventManifest(
            eventId: eventId,
            displayName: "Test",
            galleryBaseURL: "https://example.com/s/",
            enabledCaptureModes: [.single4x6],
            templates: [
                TemplateCatalogEntry(
                    id: "removed_frame",
                    layoutFileName: "single_4x6_removed_frame.json",
                    captureMode: .single4x6,
                    displayName: "Removed",
                    voiceAliases: []
                ),
                TemplateCatalogEntry(
                    id: "kept_frame",
                    layoutFileName: "single_4x6_kept_frame.json",
                    captureMode: .single4x6,
                    displayName: "Kept",
                    voiceAliases: []
                ),
            ],
            defaultTemplateByMode: ["single_4x6": "kept_frame"]
        )

        var draft = EventSetupDraft.from(manifest: previous)
        draft.templates.removeAll { $0.id == "removed_frame" }

        EventTemplateAssetPruner().pruneAfterCatalogChange(
            eventId: eventId,
            previousManifest: previous,
            newDraft: draft
        )

        XCTAssertFalse(FileManager.default.fileExists(atPath: removedLayoutURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: removedOverlayURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: keptLayoutURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: keptOverlayURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: sharedURL.path))
    }
}