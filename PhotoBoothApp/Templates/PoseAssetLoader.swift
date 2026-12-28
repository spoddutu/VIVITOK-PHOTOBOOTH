import UIKit

enum PoseAssetLoaderError: LocalizedError {
    case missingImage(String)

    var errorDescription: String? {
        switch self {
        case .missingImage(let name): return "Pose image not found: \(name)"
        }
    }
}

struct PoseAssetLoader: Sendable {
    func image(for pose: PoseDescriptor) throws -> UIImage {
        let url = BoothContentPaths.poseImageURL(fileName: pose.imageFileName)
        guard let image = UIImage(contentsOfFile: url.path) else {
            throw PoseAssetLoaderError.missingImage(pose.imageFileName)
        }
        return image
    }
}