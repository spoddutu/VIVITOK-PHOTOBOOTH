import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// SQLite persistence for pending object uploads.
actor OfflineQueueStore {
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
        CREATE TABLE IF NOT EXISTS pending_uploads (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            session_id TEXT NOT NULL,
            event_id TEXT NOT NULL,
            asset_id TEXT NOT NULL,
            object_key TEXT NOT NULL,
            local_path TEXT NOT NULL,
            state TEXT NOT NULL DEFAULT 'pending',
            attempts INTEGER NOT NULL DEFAULT 0,
            last_error TEXT,
            UNIQUE(session_id, asset_id)
        );
        CREATE INDEX IF NOT EXISTS idx_pending_uploads_state ON pending_uploads(state);
        """
        execute(sql)
    }

    func enqueueSessionItems(_ items: [PendingUploadRow]) async throws {
        openDatabaseIfNeeded()
        guard ensureOpen() else { throw OfflineQueueError.databaseUnavailable }

        let sql = """
        INSERT INTO pending_uploads (session_id, event_id, asset_id, object_key, local_path, state, attempts, last_error)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(session_id, asset_id) DO UPDATE SET
            object_key = excluded.object_key,
            local_path = excluded.local_path,
            state = excluded.state,
            attempts = excluded.attempts,
            last_error = excluded.last_error;
        """

        for item in items {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
                throw OfflineQueueError.insertFailed
            }
            defer { sqlite3_finalize(statement) }

            sqlite3_bind_text(statement, 1, item.sessionId.uuidString, -1, sqliteTransient)
            sqlite3_bind_text(statement, 2, item.eventId, -1, sqliteTransient)
            sqlite3_bind_text(statement, 3, item.assetId, -1, sqliteTransient)
            sqlite3_bind_text(statement, 4, item.objectKey, -1, sqliteTransient)
            sqlite3_bind_text(statement, 5, item.localFilePath, -1, sqliteTransient)
            sqlite3_bind_text(statement, 6, item.state.rawValue, -1, sqliteTransient)
            sqlite3_bind_int(statement, 7, Int32(item.attempts))
            if let lastError = item.lastError {
                sqlite3_bind_text(statement, 8, lastError, -1, sqliteTransient)
            } else {
                sqlite3_bind_null(statement, 8)
            }

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw OfflineQueueError.insertFailed
            }
        }
    }

    func fetchWorkBatch(limit: Int = 8) async -> [PendingUploadRow] {
        openDatabaseIfNeeded()
        guard ensureOpen() else { return [] }

        let sql = """
        SELECT id, session_id, event_id, asset_id, object_key, local_path, state, attempts, last_error
        FROM pending_uploads
        WHERE state IN ('pending', 'failed')
        ORDER BY id ASC
        LIMIT ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return [] }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(limit))

        var rows: [PendingUploadRow] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let id = sqlite3_column_int64(statement, 0)
            let sessionString = String(cString: sqlite3_column_text(statement, 1))
            let eventId = String(cString: sqlite3_column_text(statement, 2))
            let assetId = String(cString: sqlite3_column_text(statement, 3))
            let objectKey = String(cString: sqlite3_column_text(statement, 4))
            let localPath = String(cString: sqlite3_column_text(statement, 5))
            let stateRaw = String(cString: sqlite3_column_text(statement, 6))
            let attempts = Int(sqlite3_column_int(statement, 7))
            let lastError = sqlite3_column_text(statement, 8).map { String(cString: $0) }
            guard let sessionId = UUID(uuidString: sessionString),
                  let state = UploadItemState(rawValue: stateRaw) else { continue }
            rows.append(
                PendingUploadRow(
                    id: id,
                    sessionId: sessionId,
                    eventId: eventId,
                    assetId: assetId,
                    objectKey: objectKey,
                    localFilePath: localPath,
                    state: state,
                    attempts: attempts,
                    lastError: lastError
                )
            )
        }
        return rows
    }

    func updateState(id: Int64, state: UploadItemState, attempts: Int, lastError: String?) async {
        openDatabaseIfNeeded()
        guard ensureOpen() else { return }
        let sql = "UPDATE pending_uploads SET state = ?, attempts = ?, last_error = ? WHERE id = ?;"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, state.rawValue, -1, sqliteTransient)
        sqlite3_bind_int(statement, 2, Int32(attempts))
        if let lastError {
            sqlite3_bind_text(statement, 3, lastError, -1, sqliteTransient)
        } else {
            sqlite3_bind_null(statement, 3)
        }
        sqlite3_bind_int64(statement, 4, id)
        _ = sqlite3_step(statement)
    }

    func pendingCount() async -> Int {
        openDatabaseIfNeeded()
        guard ensureOpen() else { return 0 }
        let sql = "SELECT COUNT(*) FROM pending_uploads WHERE state IN ('pending', 'failed', 'uploading');"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return 0 }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int(statement, 0))
    }

    private func ensureOpen() -> Bool { db != nil }

    private func execute(_ sql: String) {
        var error: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &error) != SQLITE_OK, let error {
            sqlite3_free(error)
        }
    }

    private static var databaseURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("PhotoBooth/upload_queue.sqlite", isDirectory: false)
    }
}

enum OfflineQueueError: LocalizedError {
    case databaseUnavailable
    case insertFailed

    var errorDescription: String? {
        switch self {
        case .databaseUnavailable: return "Upload queue database is unavailable."
        case .insertFailed: return "Could not enqueue upload."
        }
    }
}