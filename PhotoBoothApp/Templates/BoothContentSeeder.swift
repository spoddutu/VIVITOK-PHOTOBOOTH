import Foundation

/// Copies bundled seed assets into the on-iPad content library when missing.
enum BoothContentSeeder {
    private static let seedMarkerFileName = ".seeded_v1"
    /// Bump when bundled `sample-event` / `demo-event` manifests change; refresh overwrites those manifests once.
    private static let bundledManifestRevisionKey = "boothContent.bundledManifestRevision"
    private static let currentBundledManifestRevision = 5

    static func seedIfNeeded(bundle: Bundle = .main) {
        BoothContentPaths.prepareLibraryAtLaunch()
        guard (try? BoothContentPaths.ensureDirectories()) != nil else { return }

        let marker = BoothContentPaths.contentRoot.appendingPathComponent(seedMarkerFileName)
        if !FileManager.default.fileExists(atPath: marker.path) {
            copySeedTemplates(bundle: bundle)
            copySeedPoses(bundle: bundle)
            copySeedStickers(bundle: bundle)
            copySeedEvents(bundle: bundle, overwrite: true)
            try? Data("ok".utf8).write(to: marker)
        }

        copySeedTemplates(bundle: bundle)
        copySeedPoses(bundle: bundle)
        copySeedStickers(bundle: bundle)
        refreshBundledManifestsIfNeeded(bundle: bundle)
    }

    /// Re-copy bundled event manifests after template renames (e.g. `sample_template.json` → `grid_4x6_sample.json`).
    private static func refreshBundledManifestsIfNeeded(bundle: Bundle) {
        let stored = UserDefaults.standard.integer(forKey: bundledManifestRevisionKey)
        guard stored < currentBundledManifestRevision else { return }
        copySeedEvents(bundle: bundle, overwrite: true)
        if stored < 4 {
            for name in ["single_4x6_template1.json", "single_4x6-template1.png"] {
                replaceBundledResource(name: name, in: BoothContentPaths.templatesURL, bundle: bundle)
            }
        }
        if stored < 5 {
            for name in ["single_4x6_template2.json", "single_4x6-template2.png"] {
                replaceBundledResource(name: name, in: BoothContentPaths.templatesURL, bundle: bundle)
            }
        }
        UserDefaults.standard.set(currentBundledManifestRevision, forKey: bundledManifestRevisionKey)
    }

    private static func copySeedTemplates(bundle: Bundle) {
        let names = [
            "grid_4x6_sample.json",
            "single_4x6_sample.json",
            "single_4x6_template1.json",
            "single_4x6_template2.json",
            "sample_overlay.png",
            "single_4x6-template1.png",
            "single_4x6-template2.png",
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

    private static func copySeedEvents(bundle: Bundle, overwrite: Bool) {
        let events: [(id: String, manifestResource: String)] = [
            (EventManifest.bundledSampleId, "sample_event_manifest.json"),
            ("demo-event", "demo_event_manifest.json"),
        ]
        for event in events {
            let destDir = BoothContentPaths.eventsURL(eventId: event.id)
            try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
            let dest = destDir.appendingPathComponent("manifest.json")
            if FileManager.default.fileExists(atPath: dest.path) {
                if overwrite {
                    try? FileManager.default.removeItem(at: dest)
                } else {
                    continue
                }
            }
            copyBundledResource(
                name: event.manifestResource,
                to: destDir,
                destFileName: "manifest.json",
                bundle: bundle
            )
        }
    }

    private static func replaceBundledResource(name: String, in directory: URL, bundle: Bundle) {
        let dest = directory.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: dest.path) {
            try? FileManager.default.removeItem(at: dest)
        }
        copyBundledResource(name: name, to: directory, bundle: bundle)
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