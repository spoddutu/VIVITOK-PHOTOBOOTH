import XCTest
@testable import PhotoBoothApp

final class AnimatedCaptureModesTests: XCTestCase {
    func testManifestRunnableWithBoomerangOnlyAndNoTemplates() {
        let manifest = EventManifest(
            eventId: "test-event",
            displayName: "Test",
            rentalContactInfo: nil,
            galleryBaseURL: "https://example.com/s",
            googleReviewURL: nil,
            enabledCaptureModes: [.boomerang],
            templates: [],
            defaultTemplateByMode: [:],
            poses: [],
            stickersEnabled: true,
            maxStickersPerRound: 15,
            stickers: [],
            printEnabled: true,
            maxPrintsPerSession: nil
        )
        let validation = EventManifestLoader().validate(manifest)
        XCTAssertTrue(validation.isRunnable, validation.warnings.joined(separator: "; "))
    }

    func testCaptureModeAnimatedFlags() {
        XCTAssertTrue(EventTemplate.CaptureMode.boomerang.isAnimated)
        XCTAssertTrue(EventTemplate.CaptureMode.gifLoop.isAnimated)
        XCTAssertFalse(EventTemplate.CaptureMode.single4x6.isAnimated)
    }

    func testSessionShareContentTypes() {
        XCTAssertEqual(SessionUploader.contentType(forObjectKey: "a/b.jpg"), "image/jpeg")
        XCTAssertEqual(SessionUploader.contentType(forObjectKey: "a/b.mp4"), "video/mp4")
        XCTAssertEqual(SessionUploader.contentType(forObjectKey: "a/b.gif"), "image/gif")
        XCTAssertEqual(SessionUploader.contentType(forObjectKey: "a/manifest.json"), "application/json")
    }
}