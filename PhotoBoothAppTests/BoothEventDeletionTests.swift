import XCTest
@testable import PhotoBoothApp

final class BoothEventDeletionTests: XCTestCase {
    func testDeleteEventRemovesFolder() throws {
        let eventId = "delete-me-\(UUID().uuidString)"
        let folder = BoothContentPaths.eventsURL(eventId: eventId)
        defer { try? FileManager.default.removeItem(at: folder) }

        try EventManifestWriter().ensureEventTree(eventId: eventId)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))

        try BoothEventDeletion().deleteEvent(eventId: eventId, activeEventId: "other-active")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    func testCannotDeleteActiveEvent() {
        XCTAssertThrowsError(try BoothEventDeletion().deleteEvent(eventId: "active", activeEventId: "active")) { error in
            XCTAssertTrue(error is BoothEventDeletionError)
        }
    }
}