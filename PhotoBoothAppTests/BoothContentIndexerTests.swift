import XCTest
@testable import PhotoBoothApp

final class BoothContentIndexerTests: XCTestCase {
    func testReindexBuildsTemplateCatalogFromEventLayouts() throws {
        let eventId = "unit-test-\(UUID().uuidString)"
        let eventsRoot = BoothContentPaths.eventsURL(eventId: eventId)
        defer { try? FileManager.default.removeItem(at: eventsRoot) }

        let writer = EventManifestWriter()
        try writer.ensureEventTree(eventId: eventId)

        let layout = try LayoutPreset.singleOneSlot.makeLayout(
            templateId: "single_4x6_unit",
            displayName: "Unit Layout",
            overlayFileName: "overlay.png"
        )
        let layoutURL = BoothContentPaths.eventTemplatesURL(eventId: eventId)
            .appendingPathComponent("single_4x6_unit.json")
        try writer.writeLayout(layout, to: layoutURL)

        let prior = EventManifest(
            eventId: eventId,
            displayName: "Prior Name",
            galleryBaseURL: "https://example.com/s/",
            enabledCaptureModes: [.single4x6],
            templates: [],
            defaultTemplateByMode: [:]
        )

        let result = try BoothContentIndexer().reindex(eventId: eventId, preserving: prior)

        XCTAssertEqual(result.manifest.displayName, "Prior Name")
        XCTAssertEqual(result.manifest.templates.count, 1)
        XCTAssertEqual(result.manifest.templates[0].layoutFileName, "single_4x6_unit.json")
        XCTAssertEqual(result.manifest.defaultTemplateByMode["single_4x6"], "single_4x6_unit")
    }
}