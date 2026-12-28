import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Local SQLite persistence for end-of-session ratings.
actor ReviewStore {
    private var db: OpaquePointer?
    private var didOpen = false

    private func openDatabaseIfNeeded() {
        guard !didOpen else { return }
        didOpen = true
        let url = Self.databaseURL
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if sqlite3_open(url.path, &db) != SQLITE_OK {
            db = nil
            return
        }
        let sql = """
        CREATE TABLE IF NOT EXISTS session_reviews (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_id TEXT NOT NULL,
            session_id TEXT NOT NULL,
            rating INTEGER NOT NULL,
            tags TEXT NOT NULL,
            created_at REAL NOT NULL,
            synced INTEGER NOT NULL DEFAULT 0
        );
        """
        execute(sql)
    }

    func insert(_ review: SessionReview) async throws {
        openDatabaseIfNeeded()
        guard ensureOpen() else { throw ReviewStoreError.databaseUnavailable }
        let tagsJSON = try JSONEncoder().encode(review.tags)
        guard let tagsString = String(data: tagsJSON, encoding: .utf8) else {
            throw ReviewStoreError.encodingFailed
        }
        let sql = """
        INSERT INTO session_reviews (event_id, session_id, rating, tags, created_at, synced)
        VALUES (?, ?, ?, ?, ?, ?);
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw ReviewStoreError.insertFailed
        }
        defer { sqlite3_finalize(statement) }

        sqlite3_bind_text(statement, 1, review.eventId, -1, sqliteTransient)
        sqlite3_bind_text(statement, 2, review.sessionId.uuidString, -1, sqliteTransient)
        sqlite3_bind_int(statement, 3, Int32(review.rating))
        sqlite3_bind_text(statement, 3 + 1, tagsString, -1, sqliteTransient)
        sqlite3_bind_double(statement, 5, review.createdAt.timeIntervalSince1970)
        sqlite3_bind_int(statement, 6, review.synced ? 1 : 0)

        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw ReviewStoreError.insertFailed
        }
    }

    func summary() async -> ReviewSummary {
        openDatabaseIfNeeded()
        guard ensureOpen() else {
            return ReviewSummary(reviewCount: 0, averageRating: 0, tagCounts: [:])
        }
        var count = 0
        var totalRating = 0
        var tagCounts: [String: Int] = [:]

        let sql = "SELECT rating, tags FROM session_reviews ORDER BY created_at DESC LIMIT 500;"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            return ReviewSummary(reviewCount: 0, averageRating: 0, tagCounts: [:])
        }
        defer { sqlite3_finalize(statement) }

        while sqlite3_step(statement) == SQLITE_ROW {
            count += 1
            totalRating += Int(sqlite3_column_int(statement, 0))
            if let cString = sqlite3_column_text(statement, 1) {
                let json = String(cString: cString)
                if let data = json.data(using: .utf8),
                   let tags = try? JSONDecoder().decode([String].self, from: data) {
                    for tag in tags {
                        tagCounts[tag, default: 0] += 1
                    }
                }
            }
        }

        let average = count > 0 ? Double(totalRating) / Double(count) : 0
        return ReviewSummary(reviewCount: count, averageRating: average, tagCounts: tagCounts)
    }

    private func ensureOpen() -> Bool {
        db != nil
    }

    private func execute(_ sql: String) {
        var error: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &error) != SQLITE_OK {
            if let error {
                sqlite3_free(error)
            }
        }
    }

    private static var databaseURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("PhotoBooth/reviews.sqlite", isDirectory: false)
    }
}

enum ReviewStoreError: LocalizedError {
    case databaseUnavailable
    case encodingFailed
    case insertFailed

    var errorDescription: String? {
        switch self {
        case .databaseUnavailable: return "Review database is unavailable."
        case .encodingFailed: return "Could not encode review tags."
        case .insertFailed: return "Could not save review."
        }
    }
}