import Foundation

enum EventPendingImportFiles {
    static func removeTemporaryImport(at url: URL?) {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }
}