import Foundation
import UIKit

enum TemplateLoaderError: LocalizedError {
    case missingResource(String)
    case decodeFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .missingResource(let name):
            return "Template not found: \(name)"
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
        return try loadTemplate(from: url)
    }

    func loadTemplate(from url: URL) throws -> EventTemplate {
        let data = try Data(contentsOf: url)
        do {
            let decoder = JSONDecoder()
            return try decoder.decode(EventTemplate.self, from: data)
        } catch {
            throw TemplateLoaderError.decodeFailed(underlying: error)
        }
    }

    func overlayImage(named assetPath: String, bundle: Bundle = .main) throws -> UIImage {
        try overlayImage(named: assetPath, templatesDirectory: nil, bundle: bundle)
    }

    func overlayImage(
        named assetPath: String,
        templatesDirectory: URL? = nil,
        eventId: String? = nil,
        bundle: Bundle = .main
    ) throws -> UIImage {
        let fileName = (assetPath as NSString).lastPathComponent
        if let eventId {
            let eventURL = BoothContentPaths.eventTemplatesURL(eventId: eventId).appendingPathComponent(fileName)
            if let image = UIImage(contentsOfFile: eventURL.path) {
                return image
            }
        }
        if let dir = templatesDirectory {
            let diskURL = dir.appendingPathComponent(fileName)
            if let image = UIImage(contentsOfFile: diskURL.path) {
                return image
            }
        }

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