import XCTest
@testable import PhotoBoothApp

final class LayoutPresetLibraryTests: XCTestCase {
    func testPresetProducesNamingCompatibleLayout() throws {
        let layout = try LayoutPreset.singleOneSlot.makeLayout(
            templateId: "single_4x6_test",
            displayName: "Test",
            overlayFileName: "overlay.png"
        )
        XCTAssertEqual(layout.captureMode, .single4x6)
        XCTAssertEqual(layout.slots.count, 1)
        XCTAssertEqual(layout.overlay.assetPath, "overlay.png")
    }

    func testStripPresetHasSixSlots() throws {
        let layout = try LayoutPreset.stripDual.makeLayout(
            templateId: "strip_2x6_test",
            displayName: "Strip",
            overlayFileName: "strip.png"
        )
        XCTAssertEqual(layout.captureMode, .strip2x6)
        XCTAssertEqual(layout.slots.count, 6)
    }

    func testEventIdValidation() {
        XCTAssertTrue(EventSetupSlug.isValidEventId("demo-event"))
        XCTAssertTrue(EventSetupSlug.isValidEventId("my_wedding"))
        XCTAssertFalse(EventSetupSlug.isValidEventId("UPPER"))
        XCTAssertFalse(EventSetupSlug.isValidEventId(""))
    }

    func testLayoutBaseName() {
        XCTAssertEqual(
            EventSetupSlug.layoutBaseName(captureMode: .single4x6, variantSlug: "birthday-frame"),
            "single_4x6_birthday_frame"
        )
    }
}