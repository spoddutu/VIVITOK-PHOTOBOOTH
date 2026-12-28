import CoreImage
import Foundation

struct StyleDescriptor: Identifiable, Equatable, Sendable {
    var id: String
    var displayName: String
    var isCloud: Bool
    var isAvailable: Bool

    init(id: String, displayName: String, isCloud: Bool = false, isAvailable: Bool = true) {
        self.id = id
        self.displayName = displayName
        self.isCloud = isCloud
        self.isAvailable = isAvailable
    }
}

enum StyleProviderError: LocalizedError {
    case unknownStyle(String)
    case cloudUnavailable
    case modelMissing(String)

    var errorDescription: String? {
        switch self {
        case .unknownStyle(let id): return "Unknown style \(id)"
        case .cloudUnavailable: return "Coming soon"
        case .modelMissing(let name): return "Style model \(name) is not bundled"
        }
    }
}

protocol StyleProvider: Sendable {
    var providerID: String { get }
    func availableStyles() -> [StyleDescriptor]
    func apply(style: StyleDescriptor, to image: CIImage) async throws -> CIImage
}

enum StyleProviderRouter {
  static func apply(
    style: StyleDescriptor,
    to image: CIImage,
    providers: [any StyleProvider]
  ) async throws -> CIImage {
    for provider in providers {
      if provider.availableStyles().contains(where: { $0.id == style.id }) {
        return try await provider.apply(style: style, to: image)
      }
    }
    throw StyleProviderError.unknownStyle(style.id)
  }
}