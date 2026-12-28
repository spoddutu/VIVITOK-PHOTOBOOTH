import Foundation
import UIKit

enum TemplateLoaderError: LocalizedError {
    case missingResource(String)
    case decodeFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .missingResource(let name):
            return "Template not found in bundle: \(name)"
        case .decodeFailed(let underlying):
            return "Failed to decode template: \(underlying.localizedDescription)"
        }
    }
}

struct TemplateLoader: Sendable {
    func loadTemplate(named name: String, bundle: Bundle = .main) throws -> EventTemplate {
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw TemplateLoaderError.missingResource(name)
        }
        let data = try Data(contentsOf: url)
        do {
            let decoder = JSONDecoder()
            return try decoder.decode(EventTemplate.self, from: data)
        } catch {
            throw TemplateLoaderError.decodeFailed(underlying: error)
        }
    }

    func overlayImage(named assetPath: String, bundle: Bundle = .main) throws -> UIImage {
        let base = (assetPath as NSString).lastPathComponent
        let name = (base as NSString).deletingPathExtension
        let ext = (base as NSString).pathExtension.isEmpty ? "png" : (base as NSString).pathExtension
        guard let url = bundle.url(forResource: name, withExtension: ext) else {
            throw TemplateLoaderError.missingResource(assetPath)
        }
        guard let image = UIImage(contentsOfFile: url.path) else {
            throw TemplateLoaderError.missingResource(assetPath)
        }
        return image
    }
}