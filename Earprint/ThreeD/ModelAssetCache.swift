import CryptoKit
import Foundation

/// Only a bundled manifest can choose an asset. No device name, vendor ID or HealthKit field
/// is sent with a request. The OS can reclaim this cache under storage pressure.
actor ModelAssetCache {
    static let shared = ModelAssetCache()
    enum Failure: Error { case invalidAsset, badResponse, corrupt }
    typealias Fetch = @Sendable (URL) async throws -> Data

    private let directory: URL
    private let fetch: Fetch
    private let budget: Int
    private var requests: [String: Task<URL, Error>] = [:]

    init(directory: URL = URL.cachesDirectory.appending(path: "HeadphoneModels", directoryHint: .isDirectory),
         budget: Int = 160 * 1024 * 1024, fetch: Fetch? = nil) {
        self.directory = directory
        self.budget = budget
        self.fetch = fetch ?? { url in
            let config = URLSessionConfiguration.ephemeral
            config.urlCache = nil
            config.httpCookieStorage = nil
            config.urlCredentialStorage = nil
            config.timeoutIntervalForRequest = 20
            config.timeoutIntervalForResource = 60
            let session = URLSession(configuration: config)
            defer { session.finishTasksAndInvalidate() }
            let (temp, response) = try await session.download(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.url == url, let bytes = try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  bytes <= 32 * 1024 * 1024 else { throw Failure.badResponse }
            return try Data(contentsOf: temp)
        }
    }

    private static func endpoint(for hash: String) -> URL {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-localModelPacks") {
            return URL(string: "http://127.0.0.1:18763/\(hash).usdz")!
        }
        #endif
        return URL(string: "https://earprint.popcornnn.xyz/models/\(hash).usdz")!
    }

    private static func valid(_ data: Data, hash: String, count: Int) -> Bool {
        data.count == count && data.starts(with: [0x50, 0x4b, 0x03, 0x04]) &&
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == hash
    }

    func file(for model: CollectionModel, download: Bool) async throws -> URL? {
        guard let hash = model.sha256, hash.count == 64, hash.allSatisfy(\.isHexDigit),
              model.bytes > 0, model.bytes <= 32 * 1024 * 1024 else { throw Failure.invalidAsset }
        if let task = requests[hash] { return try await task.value }
        let url = directory.appending(path: hash + ".usdz")
        let files = FileManager.default
        if let data = try? Data(contentsOf: url, options: .mappedIfSafe) {
            if Self.valid(data, hash: hash, count: model.bytes) {
                try? files.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
                return url
            }
            try? files.removeItem(at: url)
        }
        guard download else { return nil }
        let request = Task { [fetch, directory] in
            let data = try await fetch(Self.endpoint(for: hash))
            guard Self.valid(data, hash: hash, count: model.bytes) else { throw Failure.corrupt }
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return url
        }
        requests[hash] = request
        defer { requests[hash] = nil }
        let result = try await request.value
        trim(keeping: result)
        return result
    }

    private func trim(keeping current: URL) {
        let files = FileManager.default
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        guard let urls = try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) else { return }
        var total = 0
        var candidates: [(URL, Date, Int)] = []
        for url in urls where url.pathExtension == "usdz" {
            guard let metadata = try? url.resourceValues(forKeys: keys), let bytes = metadata.fileSize else { continue }
            total += bytes
            if url != current { candidates.append((url, metadata.contentModificationDate ?? .distantPast, bytes)) }
        }
        for (url, _, bytes) in candidates.sorted(by: { $0.1 < $1.1 }) where total > budget {
            do { try files.removeItem(at: url); total -= bytes } catch { continue }
        }
    }
}
