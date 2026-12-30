import Foundation

enum BoothEventDeletionError: LocalizedError {
    case cannotDeleteActiveEvent
    case eventNotFound

    var errorDescription: String? {
        switch self {
        case .cannotDeleteActiveEvent:
            return "Switch active event before deleting this one."
        case .eventNotFound:
            return "Event folder was not found."
        }
    }
}

struct BoothEventDeletion: Sendable {
    func deleteEvent(eventId: String, activeEventId: String) throws {
        guard eventId != activeEventId else { throw BoothEventDeletionError.cannotDeleteActiveEvent }
        let folder = BoothContentPaths.eventsURL(eventId: eventId)
        let fm = FileManager.default
        guard fm.fileExists(atPath: folder.path) else { throw BoothEventDeletionError.eventNotFound }
        try fm.removeItem(at: folder)
    }
}