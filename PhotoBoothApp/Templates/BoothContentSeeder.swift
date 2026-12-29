import Foundation

/// Copies bundled seed assets into the on-iPad content library when missing.
enum BoothContentSeeder {
    private static let seedMarkerFileName = ".seeded_v1"

    static func seedIfNeeded(bundle: Bundle = .main) {
        BoothContentPaths.prepareLibraryAtLaunch()
        guard (try? BoothContentPaths.ensureDirectories()) != nil else { return }

        let marker = BoothContentPaths.contentRoot.appendingPathComponent(seedMarkerFileName)
        if FileManager.default.fileExists(atPath: marker.path) {
            return
        }

        copySeedTemplates(bundle: bundle)
        copySeedPoses(bundle: bundle)
        copySeedStickers(bundle: bundle)
        copySeedEvents(bundle: bundle)

        try? Data("ok".utf8).write(to: marker)
    }

    private static func copySeedTemplates(bundle: Bundle) {
        let names = [
            "grid_4x6_sample.json",
            "single_4x6_sample.json",
            "sample_overlay.png",
        ]
        for name in names {
            copyBundledResource(name: name, to: BoothContentPaths.templatesURL, bundle: bundle)
        }
    }

    private static func copySeedPoses(bundle: Bundle) {
        for name in ["pose_peace.png", "pose_wink.png"] {
            copyBundledResource(name: name, to: BoothContentPaths.posesURL, bundle: bundle)
        }
    }

    private static func copySeedStickers(bundle: Bundle) {
        for name in ["sticker_heart.png", "sticker_star.png"] {
            copyBundledResource(name: name, to: BoothContentPaths.stickersURL, bundle: bundle)
        }
    }

    private static func copySeedEvents(bundle: Bundle) {
        let events: [(id: String, manifestResource: String)] = [
            (EventManifest.bundledSampleId, "sample_event_manifest.json"),
            ("demo-event", "demo_event_manifest.json"),
        ]
        for event in events {
            let destDir = BoothContentPaths.eventsURL(eventId: event.id)
            try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
            let dest = destDir.appendingPathComponent("manifest.json")
            guard !FileManager.default.fileExists(atPath: dest.path) else { continue }
            copyBundledResource(
                name: event.manifestResource,
                to: destDir,
                destFileName: "manifest.json",
                bundle: bundle
            )
        }
    }

    private static func copyBundledResource(
        name: String,
        to directory: URL,
        destFileName: String? = nil,
        bundle: Bundle
    ) {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        guard let source = bundle.url(forResource: base, withExtension: ext.isEmpty ? nil : ext) else {
            return
        }
        let fileName = destFileName ?? name
        let dest = directory.appendingPathComponent(fileName)
        guard !FileManager.default.fileExists(atPath: dest.path) else { return }
        try? FileManager.default.copyItem(at: source, to: dest)
    }
}