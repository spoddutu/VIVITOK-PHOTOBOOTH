import CryptoKit
import Foundation

enum ObjectStorageUploadError: LocalizedError {
    case notConfigured
    case invalidResponse
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Object storage is not configured."
        case .invalidResponse: return "Invalid storage response."
        case .httpStatus(let code): return "Upload failed (HTTP \(code))."
        }
    }
}

/// Minimal Sig V4 PUT client for S3 / Cloudflare R2.
actor S3CompatibleUploader {
    private let config: ObjectStorageConfig
    private let session: URLSession

    init(config: ObjectStorageConfig, session: URLSession = .shared) {
        self.config = config
        self.session = session
    }

    func upload(data: Data, objectKey: String, contentType: String) async throws {
        guard config.isConfigured else { throw ObjectStorageUploadError.notConfigured }

        let host = "\(config.bucketName).\(config.endpointHost)"
        let path = "/\(objectKey)"
        var urlComponents = URLComponents()
        urlComponents.scheme = "https"
        urlComponents.host = host
        urlComponents.percentEncodedPath = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        guard let url = urlComponents.url else { throw ObjectStorageUploadError.invalidResponse }

        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.httpBody = data
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("\(data.count)", forHTTPHeaderField: "Content-Length")

        let now = Date()
        sign(request: &request, body: data, objectKey: objectKey, host: host, date: now)

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ObjectStorageUploadError.invalidResponse }
        guard (200 ... 299).contains(http.statusCode) else {
            throw ObjectStorageUploadError.httpStatus(http.statusCode)
        }
    }

    private func sign(request: inout URLRequest, body: Data, objectKey: String, host: String, date: Date) {
        let amzDate = Self.amzDateString(date)
        let dateStamp = Self.dateStamp(date)
        let payloadHash = SHA256.hash(data: body).hexLowercased
        let canonicalURI = "/" + objectKey.split(separator: "/").map { segment in
            segment.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String(segment)
        }.joined(separator: "/")
        let canonicalHeaders = "content-type:\(request.value(forHTTPHeaderField: "Content-Type") ?? "")\nhost:\(host)\nx-amz-content-sha256:\(payloadHash)\nx-amz-date:\(amzDate)\n"
        let signedHeaders = "content-type;host;x-amz-content-sha256;x-amz-date"
        let canonicalRequest = [
            "PUT",
            canonicalURI,
            "",
            canonicalHeaders,
            signedHeaders,
            payloadHash,
        ].joined(separator: "\n")

        let credentialScope = "\(dateStamp)/\(config.region)/s3/aws4_request"
        let stringToSign = [
            "AWS4-HMAC-SHA256",
            amzDate,
            credentialScope,
            SHA256.hash(data: Data(canonicalRequest.utf8)).hexLowercased,
        ].joined(separator: "\n")

        let signingKey = Self.signingKey(secret: config.secretAccessKey, dateStamp: dateStamp, region: config.region)
        let signature = Data(HMAC<SHA256>.authenticationCode(for: Data(stringToSign.utf8), using: signingKey))
            .hexLowercased

        let authorization = "AWS4-HMAC-SHA256 Credential=\(config.accessKeyID)/\(credentialScope), SignedHeaders=\(signedHeaders), Signature=\(signature)"
        request.setValue(amzDate, forHTTPHeaderField: "x-amz-date")
        request.setValue(payloadHash, forHTTPHeaderField: "x-amz-content-sha256")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        request.setValue(host, forHTTPHeaderField: "Host")
    }

    private static func amzDateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    private static func dateStamp(_ date: Date) -> String {
        String(amzDateString(date).prefix(8))
    }

    private static func signingKey(secret: String, dateStamp: String, region: String) -> SymmetricKey {
        let kSecret = SymmetricKey(data: Data("AWS4\(secret)".utf8))
        let kDate = HMAC<SHA256>.authenticationCode(for: Data(dateStamp.utf8), using: kSecret)
        let kRegion = HMAC<SHA256>.authenticationCode(for: Data(region.utf8), using: SymmetricKey(data: Data(kDate)))
        let kService = HMAC<SHA256>.authenticationCode(for: Data("s3".utf8), using: SymmetricKey(data: Data(kRegion)))
        let kSigning = HMAC<SHA256>.authenticationCode(for: Data("aws4_request".utf8), using: SymmetricKey(data: Data(kService)))
        return SymmetricKey(data: Data(kSigning))
    }
}

private extension Data {
    var hexLowercased: String {
        map { String(format: "%02x", $0) }.joined()
    }
}

private extension SHA256.Digest {
    var hexLowercased: String {
        Data(self).hexLowercased
    }
}