import UIKit

enum StickerAssetLoaderError: LocalizedError {
    case missingImage(String)

    var errorDescription: String? {
        switch self {
        case .missingImage(let name): return "Sticker image not found: \(name)"
        }
    }
}

struct StickerAssetLoader: Sendable {
    func image(for descriptor: StickerDescriptor, eventId: String) throws -> UIImage {
        guard let url = BoothContentPaths.stickerImageURL(fileName: descriptor.imageFileName, eventId: eventId),
              let image = UIImage(contentsOfFile: url.path) else {
            throw StickerAssetLoaderError.missingImage(descriptor.imageFileName)
        }
        return image
    }

    func imageIfPresent(for descriptor: StickerDescriptor, eventId: String) -> UIImage? {
        try? image(for: descriptor, eventId: eventId)
    }
}