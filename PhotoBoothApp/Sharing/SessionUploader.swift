import Foundation
import Network

/// Background uploader with reconnect retry (requirements §2.G).
actor SessionUploader {
    private let store: OfflineQueueStore
    private let uploader: S3CompatibleUploader
    private let config: ObjectStorageConfig
    private let monitor = NWPathMonitor()
    private var isMonitoring = false
    private var drainTask: Task<Void, Never>?
    private(set) var isOnline = false

    private var onPendingCountChanged: (@Sendable (Int) -> Void)?

    init(store: OfflineQueueStore, config: ObjectStorageConfig = .loadFromBundle()) {
        self.store = store
        self.config = config
        self.uploader = S3CompatibleUploader(config: config)
    }

    func setPendingCountHandler(_ handler: @escaping @Sendable (Int) -> Void) {
        onPendingCountChanged = handler
    }

    func start() {
        guard !isMonitoring else { return }
        isMonitoring = true
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            Task { await self?.handlePathUpdate(online: satisfied) }
        }
        monitor.start(queue: DispatchQueue(label: "com.vivitok.upload.path", qos: .utility))
    }

    func stop() {
        monitor.cancel()
        isMonitoring = false
        drainTask?.cancel()
    }

    func requestDrain() {
        drainTask?.cancel()
        drainTask = Task { await drainQueue() }
    }

    private func handlePathUpdate(online: Bool) async {
        isOnline = online
        if online {
            requestDrain()
        }
    }

    func drainQueue() async {
        guard config.isConfigured || ProcessInfo.processInfo.environment["PHOTOBOOTH_SIMULATE_UPLOADS"] == "1" else {
            await notifyPendingCount()
            return
        }

        let batch = await store.fetchWorkBatch()
        for row in batch {
            if Task.isCancelled { return }
            await store.updateState(id: row.id, state: .uploading, attempts: row.attempts, lastError: nil)
            do {
                let data = try Data(contentsOf: URL(fileURLWithPath: row.localFilePath))
                if ProcessInfo.processInfo.environment["PHOTOBOOTH_SIMULATE_UPLOADS"] == "1" {
                    try await Task.sleep(for: .milliseconds(30))
                } else {
                    let contentType = Self.contentType(forObjectKey: row.objectKey)
                    try await uploader.upload(data: data, objectKey: row.objectKey, contentType: contentType)
                }
                await store.updateState(id: row.id, state: .done, attempts: row.attempts + 1, lastError: nil)
            } catch {
                await store.updateState(
                    id: row.id,
                    state: .failed,
                    attempts: row.attempts + 1,
                    lastError: error.localizedDescription
                )
            }
        }
        await notifyPendingCount()
        let remaining = await store.fetchWorkBatch(limit: 1)
        if !remaining.isEmpty, isOnline {
            requestDrain()
        }
    }

    private func notifyPendingCount() async {
        let count = await store.pendingCount()
        onPendingCountChanged?(count)
    }

    static func contentType(forObjectKey objectKey: String) -> String {
        if objectKey.hasSuffix(".json") { return "application/json" }
        if objectKey.hasSuffix(".mp4") { return "video/mp4" }
        if objectKey.hasSuffix(".gif") { return "image/gif" }
        return "image/jpeg"
    }
}