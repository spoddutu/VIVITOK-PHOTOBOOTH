import Foundation

/// R2 / S3-compatible credentials — never commit secrets. Keys are read from the app Info.plist (empty in repo).
struct ObjectStorageConfig: Sendable {
    var endpointHost: String
    var bucketName: String
    var accessKeyID: String
    var secretAccessKey: String
  /// Public CDN base used in gallery manifest URLs (no trailing slash).
    var publicAssetBaseURL: String
    var region: String

    var isConfigured: Bool {
        !endpointHost.isEmpty && !bucketName.isEmpty && !accessKeyID.isEmpty && !secretAccessKey.isEmpty
    }

    static func loadFromBundle() -> ObjectStorageConfig {
        let bundle = Bundle.main
        func string(_ key: String) -> String {
            (bundle.object(forInfoDictionaryKey: key) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        return ObjectStorageConfig(
            endpointHost: string("PhotoBoothObjectStorageEndpoint"),
            bucketName: string("PhotoBoothObjectStorageBucket"),
            accessKeyID: string("PhotoBoothObjectStorageAccessKeyID"),
            secretAccessKey: string("PhotoBoothObjectStorageSecretAccessKey"),
            publicAssetBaseURL: string("PhotoBoothPublicAssetBaseURL"),
            region: string("PhotoBoothObjectStorageRegion").isEmpty ? "auto" : string("PhotoBoothObjectStorageRegion")
        )
    }
}