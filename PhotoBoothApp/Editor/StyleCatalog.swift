import Foundation

/// Aggregates on-device and cloud style providers for the editor UI.
struct StyleCatalog: Sendable {
    let providers: [any StyleProvider]

    static let live = StyleCatalog(providers: [
        CoreImageStyleProvider(),
        CoreMLStyleProvider(),
        CloudStyleProvider(),
    ])

    func allStyles() -> [StyleDescriptor] {
        providers.flatMap { $0.availableStyles() }
    }
}