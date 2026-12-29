import XCTest
@testable import PhotoBoothApp

final class TemplateNamingTests: XCTestCase {
    func testCaptureModeFromLayoutFileName() {
        XCTAssertEqual(
            TemplateNaming.captureMode(fromLayoutFileName: "single_4x6_classic.json"),
            .single4x6
        )
        XCTAssertEqual(
            TemplateNaming.captureMode(fromLayoutFileName: "grid_4x6_birthday.json"),
            .grid4x6
        )
        XCTAssertNil(TemplateNaming.captureMode(fromLayoutFileName: "legacy_sample.json"))
    }

    func testValidateMatchingLayout() {
        let entry = TemplateCatalogEntry(
            id: "single_4x6-classic",
            layoutFileName: "single_4x6_classic.json",
            captureMode: .single4x6,
            displayName: "Classic"
        )
        let layout = EventTemplate(
            templateId: "single_4x6_classic",
            displayName: "Classic",
            captureMode: .single4x6,
            canvas: EventTemplate.Canvas(widthPx: 1200, heightPx: 1800, dpi: 300),
            slots: [
                EventTemplate.PhotoSlot(
                    id: "slot1",
                    x: 0,
                    y: 0,
                    width: 100,
                    height: 100,
                    rotationDegrees: nil,
                    mirrorCrop: true
                ),
            ],
            overlay: EventTemplate.OverlayRef(assetPath: "overlay.png")
        )
        let messages = TemplateNaming.validate(entry: entry, layout: layout)
        XCTAssertTrue(messages.isEmpty)
    }

    func testValidateRejectsWrongFilePrefix() {
        let entry = TemplateCatalogEntry(
            id: "grid",
            layoutFileName: "sample_template.json",
            captureMode: .grid4x6,
            displayName: "Grid"
        )
        let messages = TemplateNaming.validate(entry: entry, layout: nil)
        XCTAssertTrue(messages.contains { $0.severity == .error && $0.message.contains("must start with") })
    }

    func testCatalogEntriesFilterBySelectedCaptureMode() {
        let manifest = EventManifest(
            eventId: "test",
            displayName: "Test",
            galleryBaseURL: "https://example.com/",
            enabledCaptureModes: [.single4x6, .grid4x6],
            templates: [
                TemplateCatalogEntry(
                    id: "a",
                    layoutFileName: "single_4x6_a.json",
                    captureMode: .single4x6,
                    displayName: "A"
                ),
                TemplateCatalogEntry(
                    id: "b",
                    layoutFileName: "grid_4x6_b.json",
                    captureMode: .grid4x6,
                    displayName: "B"
                ),
            ],
            defaultTemplateByMode: [:]
        )
        let mode: EventTemplate.CaptureMode = .single4x6
        let listed = manifest.templates.filter { $0.captureMode == mode }
        XCTAssertEqual(listed.map(\.id), ["a"])
    }
}