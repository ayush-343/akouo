import Foundation

public enum CleanupModelStoreError: Error, Sendable {
    case httpError(Int, URL)
    case downloadFailed(String)
}

public final class CleanupModelStore: Sendable {
    public let directory: URL
    public let remoteBase: URL

    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Akouo/models", isDirectory: true)
    }

    public static let defaultRemoteBase = URL(
        string: "https://huggingface.co/JustCoding343/akouo-cleanup/resolve/main"
    )!

    public init(directory: URL = defaultDirectory, remoteBase: URL = defaultRemoteBase) {
        self.directory = directory
        self.remoteBase = remoteBase
    }

    public static func modelFilename(for manifest: ModelManifest) -> String {
        "akouo-cleanup-\(manifest.version)-\(manifest.quant).gguf"
    }

    public func installed(tier: CleanupModelTier = .fast) -> (URL, ModelManifest)? {
        let manifestURL = directory.appendingPathComponent(tier.manifestFilename)
        guard let manifest = try? ModelManifest.load(from: manifestURL) else {
            return nil
        }
        let modelURL = directory.appendingPathComponent(Self.modelFilename(for: manifest))
        guard FileManager.default.fileExists(atPath: modelURL.path) else {
            return nil
        }
        do {
            try manifest.validate(modelFile: modelURL)
            return (modelURL, manifest)
        } catch {
            return nil
        }
    }

    public func download(
        tier: CleanupModelTier = .fast,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> (URL, ModelManifest) {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)

        let manifestRemote = remoteBase.appendingPathComponent(tier.manifestFilename)
        let (manifestData, manifestResp) = try await URLSession.shared.data(from: manifestRemote)
        if let http = manifestResp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw CleanupModelStoreError.httpError(http.statusCode, manifestRemote)
        }
        let manifest = try JSONDecoder().decode(ModelManifest.self, from: manifestData)
        guard manifest.promptVersion == CleanupPrompt.bundled.version else {
            throw ManifestError.promptVersionMismatch
        }

        let filename = Self.modelFilename(for: manifest)
        let modelRemote = remoteBase.appendingPathComponent(filename)
        let tmpDownload = try await downloadFile(from: modelRemote, progress: progress)
        defer { try? fm.removeItem(at: tmpDownload) }

        try manifest.validate(modelFile: tmpDownload)

        let finalModelURL = directory.appendingPathComponent(filename)
        let finalManifestURL = directory.appendingPathComponent(tier.manifestFilename)

        let stagedModelURL = directory.appendingPathComponent(".\(filename).tmp-\(UUID().uuidString)")
        let stagedManifestURL = directory.appendingPathComponent(".\(tier.manifestFilename).tmp-\(UUID().uuidString)")
        defer {
            try? fm.removeItem(at: stagedModelURL)
            try? fm.removeItem(at: stagedManifestURL)
        }

        try fm.copyItem(at: tmpDownload, to: stagedModelURL)
        try manifestData.write(to: stagedManifestURL, options: .atomic)

        if fm.fileExists(atPath: finalModelURL.path) {
            _ = try fm.replaceItemAt(finalModelURL, withItemAt: stagedModelURL)
        } else {
            try fm.moveItem(at: stagedModelURL, to: finalModelURL)
        }

        if fm.fileExists(atPath: finalManifestURL.path) {
            _ = try fm.replaceItemAt(finalManifestURL, withItemAt: stagedManifestURL)
        } else {
            try fm.moveItem(at: stagedManifestURL, to: finalManifestURL)
        }

        progress(1.0)
        return (finalModelURL, manifest)
    }

    /// Removes the installed cleanup model and manifest from disk so users can reclaim space or re-download.
    public func removeInstalled(tier: CleanupModelTier = .fast) throws {
        let fm = FileManager.default
        let manifestURL = directory.appendingPathComponent(tier.manifestFilename)
        if let manifest = try? ModelManifest.load(from: manifestURL) {
            let modelURL = directory.appendingPathComponent(Self.modelFilename(for: manifest))
            if fm.fileExists(atPath: modelURL.path) {
                try fm.removeItem(at: modelURL)
            }
        }
        if fm.fileExists(atPath: manifestURL.path) {
            try fm.removeItem(at: manifestURL)
        }
    }

    private func downloadFile(
        from url: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let delegate = DownloadDelegate(url: url, progress: progress, continuation: continuation)
            let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
            delegate.session = session
            let task = session.downloadTask(with: url)
            task.resume()
        }
    }
}

private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let url: URL
    private let progress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private let lock = NSLock()
    var session: URLSession?

    init(
        url: URL,
        progress: @escaping @Sendable (Double) -> Void,
        continuation: CheckedContinuation<URL, Error>
    ) {
        self.url = url
        self.progress = progress
        self.continuation = continuation
    }

    private func finish(_ result: Result<URL, Error>) {
        lock.lock()
        let cont = continuation
        continuation = nil
        let sess = session
        session = nil
        lock.unlock()
        sess?.finishTasksAndInvalidate()
        switch result {
        case .success(let fileURL): cont?.resume(returning: fileURL)
        case .failure(let error): cont?.resume(throwing: error)
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        progress(fraction)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            finish(.failure(CleanupModelStoreError.httpError(http.statusCode, url)))
            return
        }
        let copyURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("akouo-dl-\(UUID().uuidString).gguf")
        do {
            try FileManager.default.copyItem(at: location, to: copyURL)
            finish(.success(copyURL))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finish(.failure(error))
        }
    }
}
