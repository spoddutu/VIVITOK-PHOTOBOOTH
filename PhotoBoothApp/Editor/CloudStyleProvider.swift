import CoreImage
import Foundation

/// Cloud AI styles — v1 stub only (“Coming Soon”), no network calls.
struct CloudStyleProvider: StyleProvider {
    let providerID = "cloud"

    private static let styles: [StyleDescriptor] = [
        StyleDescriptor(id: "cloud-3d", displayName: "3D Cartoon", isCloud: true, isAvailable: false),
        StyleDescriptor(id: "cloud-anime", displayName: "Anime", isCloud: true, isAvailable: false),
        StyleDescriptor(id: "cloud-portrait", displayName: "Pro Portrait", isCloud: true, isAvailable: false),
    ]

    func availableStyles() -> [StyleDescriptor] { Self.styles }

    func apply(style: StyleDescriptor, to image: CIImage) async throws -> CIImage {
        guard Self.styles.contains(where: { $0.id == style.id }) else {
            throw StyleProviderError.unknownStyle(style.id)
        }
        throw StyleProviderError.cloudUnavailable
    }
}