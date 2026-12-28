import Foundation

struct SessionReview: Codable, Sendable, Identifiable, Equatable {
    var id: Int64?
    let eventId: String
    let sessionId: UUID
    let rating: Int
    let tags: [String]
    let createdAt: Date
    var synced: Bool

    init(
        id: Int64? = nil,
        eventId: String,
        sessionId: UUID,
        rating: Int,
        tags: [String],
        createdAt: Date = Date(),
        synced: Bool = false
    ) {
        self.id = id
        self.eventId = eventId
        self.sessionId = sessionId
        self.rating = min(5, max(1, rating))
        self.tags = tags
        self.createdAt = createdAt
        self.synced = synced
    }
}

struct ReviewSummary: Sendable, Equatable {
    var reviewCount: Int
    var averageRating: Double
    var tagCounts: [String: Int]
}