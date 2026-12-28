import Foundation
import Observation
import UIKit

struct FailedPrintJob: Codable, Sendable, Identifiable {
    var id: UUID
    var createdAt: Date
    var copies: Int
    var imageFilePath: String
    var lastError: String?
}

/// Silent AirPrint with cached `UIPrinter`, copy limits, debounce, and disk-backed retry queue.
@Observable
@MainActor
final class SilentPrintManager {
    private(set) var cachedPrinter: UIPrinter?
    private(set) var isPrinting = false
    private(set) var lastErrorMessage: String?
    private(set) var pendingRetryCount = 0

    private var lastPrintAt: Date?
    private var retryJobs: [FailedPrintJob] = []
    private let retryStoreURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        retryStoreURL = base.appendingPathComponent("PhotoBooth/print_retry_jobs.json", isDirectory: false)
        loadRetryJobs()
        restoreCachedPrinter()
    }

    func bindPrinter(_ printer: UIPrinter) {
        cachedPrinter = printer
        UserDefaults.standard.set(printer.url.absoluteString, forKey: Self.printerURLDefaultsKey)
    }

    func discoverPrinter(at url: URL) {
        let printer = UIPrinter(url: url)
        printer.contactPrinter { [weak self] available in
            Task { @MainActor in
                guard available else {
                    self?.lastErrorMessage = "Printer not available at \(url.absoluteString)."
                    return
                }
                self?.bindPrinter(printer)
            }
        }
    }

    func print(image: UIImage, copies: Int) async {
        let clamped = min(max(copies, 1), KioskSettings.maxPrintCopies)
        guard allowPrintNow() else { return }
        guard let printer = cachedPrinter else {
            lastErrorMessage = "No printer selected. Set printer URL in admin test print."
            enqueueRetry(image: image, copies: clamped, error: lastErrorMessage)
            return
        }

        isPrinting = true
        lastErrorMessage = nil
        lastPrintAt = Date()
        defer { isPrinting = false }

        for copyIndex in 0 ..< clamped {
            if Task.isCancelled { return }
            let success = await sendSilentPrint(image: image, printer: printer)
            if !success {
                enqueueRetry(image: image, copies: clamped - copyIndex, error: lastErrorMessage)
                return
            }
        }
    }

    func processRetryQueue() async {
        guard !retryJobs.isEmpty else { return }
        let jobs = retryJobs
        retryJobs.removeAll()
        persistRetryJobs()
        pendingRetryCount = 0

        for job in jobs {
            guard let image = UIImage(contentsOfFile: job.imageFilePath) else { continue }
            await print(image: image, copies: job.copies)
        }
    }

    func adminTestPrint(image: UIImage) async {
        await print(image: image, copies: 1)
    }

    private func allowPrintNow() -> Bool {
        let debounce = KioskSettings.printDebounceSeconds
        if let lastPrintAt, Date().timeIntervalSince(lastPrintAt) < debounce {
            return false
        }
        return true
    }

    private func sendSilentPrint(image: UIImage, printer: UIPrinter) async -> Bool {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .photo
        info.jobName = "VIVITOK Photo Booth"
        controller.printInfo = info
        controller.printingItem = image
        controller.showsNumberOfCopies = false

        let started = controller.print(to: printer)
        if started {
            try? await Task.sleep(for: .milliseconds(800))
            return true
        }
        lastErrorMessage = "Could not start print job."
        return false
    }

    private func enqueueRetry(image: UIImage, copies: Int, error: String?) {
        let dir = retryStoreURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("retry-\(UUID().uuidString).jpg")
        guard let data = image.jpegData(compressionQuality: 0.9) else { return }
        try? data.write(to: file, options: .atomic)
        let job = FailedPrintJob(id: UUID(), createdAt: Date(), copies: copies, imageFilePath: file.path, lastError: error)
        retryJobs.append(job)
        pendingRetryCount = retryJobs.count
        persistRetryJobs()
    }

    private func restoreCachedPrinter() {
        guard let string = UserDefaults.standard.string(forKey: Self.printerURLDefaultsKey),
              let url = URL(string: string) else { return }
        let printer = UIPrinter(url: url)
        cachedPrinter = printer
    }

    private func loadRetryJobs() {
        guard let data = try? Data(contentsOf: retryStoreURL),
              let decoded = try? JSONDecoder().decode([FailedPrintJob].self, from: data) else { return }
        retryJobs = decoded
        pendingRetryCount = decoded.count
    }

    private func persistRetryJobs() {
        guard let data = try? JSONEncoder().encode(retryJobs) else { return }
        try? data.write(to: retryStoreURL, options: .atomic)
        pendingRetryCount = retryJobs.count
    }

    private static let printerURLDefaultsKey = "PhotoBooth.CachedPrinterURL"
}