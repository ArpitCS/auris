import Foundation
import os

nonisolated enum ModelStoreError: LocalizedError {
    case listingFailed(String)
    case missingRemoteFile(String)
    case downloadFailed(file: String, reason: String)
    case sizeMismatch(file: String, expected: Int64, actual: Int64)

    var errorDescription: String? {
        switch self {
        case .listingFailed(let reason):
            return "Could not read the model file list: \(reason)"
        case .missingRemoteFile(let file):
            return "The model repository is missing \(file)."
        case .downloadFailed(let file, let reason):
            return "Downloading \(file) failed: \(reason)"
        case .sizeMismatch(let file, let expected, let actual):
            return "\(file) is incomplete (\(actual) of \(expected) bytes)."
        }
    }
}

/// Downloads, verifies and removes the Kokoro model files stored under Application Support.
///
/// An install is only considered valid when `install.json` exists and every file it lists is
/// present with the exact expected size, so a partial or interrupted download never looks installed.
nonisolated enum KokoroModelStore {
    static let repository = "mlx-community/Kokoro-82M-bf16"
    static let displayName = "Kokoro 82M"

    private static let logger = Logger(subsystem: "com.arpit.Auris", category: "ModelStore")

    static var directory: URL {
        Persistence.modelsDirectory.appendingPathComponent("kokoro-82m-bf16", isDirectory: true)
    }

    private static var manifestURL: URL {
        directory.appendingPathComponent("install.json", isDirectory: false)
    }

    // MARK: - Install state

    private struct Manifest: Codable {
        let repository: String
        let revision: String
        let files: [String: Int64]
    }

    private struct RemoteListing: Decodable {
        struct File: Decodable {
            let rfilename: String
            let size: Int64?
        }

        let sha: String
        let siblings: [File]
    }

    static func isInstalled() -> Bool {
        guard
            let data = try? Data(contentsOf: manifestURL),
            let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
            manifest.repository == repository,
            !manifest.files.isEmpty
        else {
            return false
        }

        return manifest.files.allSatisfy { name, expectedSize in
            fileSize(at: directory.appendingPathComponent(name)) == expectedSize
        }
    }

    /// Total bytes of the installed model, for display in Settings.
    static func installedSizeBytes() -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let url as URL in enumerator {
            total += fileSize(at: url) ?? 0
        }
        return total
    }

    static func remove() throws {
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
    }

    // MARK: - Install

    /// Downloads every required file, skipping ones that are already complete.
    /// - Parameter progress: called with `(bytesDownloaded, totalBytes)`.
    static func install(progress: @escaping @Sendable (Int64, Int64) -> Void) async throws {
        let listing = try await fetchListing()
        let required = try requiredFiles(from: listing)
        let totalBytes = required.reduce(Int64(0)) { $0 + $1.size }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: manifestURL)

        logger.info("Installing \(required.count) files (\(totalBytes) bytes) at revision \(listing.sha, privacy: .public)")

        var completedBytes: Int64 = 0
        progress(0, totalBytes)

        for file in required {
            try Task.checkCancellation()

            let destination = directory.appendingPathComponent(file.name)
            if fileSize(at: destination) == file.size {
                completedBytes += file.size
                progress(completedBytes, totalBytes)
                continue
            }

            let baseBytes = completedBytes
            try await download(file: file, revision: listing.sha, to: destination) { received in
                progress(baseBytes + received, totalBytes)
            }

            let actual = fileSize(at: destination) ?? 0
            guard actual == file.size else {
                try? FileManager.default.removeItem(at: destination)
                throw ModelStoreError.sizeMismatch(file: file.name, expected: file.size, actual: actual)
            }

            completedBytes += file.size
            progress(completedBytes, totalBytes)
        }

        let manifest = Manifest(
            repository: repository,
            revision: listing.sha,
            files: Dictionary(uniqueKeysWithValues: required.map { ($0.name, $0.size) })
        )
        try JSONEncoder().encode(manifest).write(to: manifestURL, options: .atomic)
        logger.info("Install complete")
    }

    // MARK: - Private

    private struct RequiredFile {
        let name: String
        let size: Int64
    }

    private static func fetchListing() async throws -> RemoteListing {
        guard let url = URL(string: "https://huggingface.co/api/models/\(repository)?blobs=true") else {
            throw ModelStoreError.listingFailed("invalid URL")
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw ModelStoreError.listingFailed("HTTP \(http.statusCode)")
            }
            return try JSONDecoder().decode(RemoteListing.self, from: data)
        } catch let error as ModelStoreError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ModelStoreError.listingFailed(error.localizedDescription)
        }
    }

    private static func requiredFiles(from listing: RemoteListing) throws -> [RequiredFile] {
        let names = ["config.json", "kokoro-v1_0.safetensors"]
            + KokoroVoice.all.map { "voices/\($0.id).safetensors" }

        let remote = Dictionary(uniqueKeysWithValues: listing.siblings.map { ($0.rfilename, $0.size) })

        return try names.map { name in
            guard let size = remote[name] ?? nil, size > 0 else {
                throw ModelStoreError.missingRemoteFile(name)
            }
            return RequiredFile(name: name, size: size)
        }
    }

    private static func download(
        file: RequiredFile,
        revision: String,
        to destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let encodedName = file.name
            .split(separator: "/")
            .map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
            .joined(separator: "/")

        guard let url = URL(string: "https://huggingface.co/\(repository)/resolve/\(revision)/\(encodedName)") else {
            throw ModelStoreError.downloadFailed(file: file.name, reason: "invalid URL")
        }

        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let downloader = FileDownloader(fileName: file.name, destination: destination, progress: progress)
        try await downloader.run(url: url)
    }

    private static func fileSize(at url: URL) -> Int64? {
        guard
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
            values.isRegularFile == true,
            let size = values.fileSize
        else {
            return nil
        }
        return Int64(size)
    }
}

/// Downloads a single file with byte-level progress and cooperative cancellation.
nonisolated private final class FileDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let fileName: String
    private let destination: URL
    private let progress: @Sendable (Int64) -> Void

    private var continuation: CheckedContinuation<Void, Error>?
    private var task: URLSessionDownloadTask?
    private var session: URLSession?
    private var moveError: Error?
    private let lock = NSLock()

    init(fileName: String, destination: URL, progress: @escaping @Sendable (Int64) -> Void) {
        self.fileName = fileName
        self.destination = destination
        self.progress = progress
    }

    func run(url: URL) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                lock.lock()
                self.continuation = continuation
                let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
                let task = session.downloadTask(with: url)
                self.session = session
                self.task = task
                lock.unlock()
                task.resume()
            }
        } onCancel: {
            lock.lock()
            let task = self.task
            lock.unlock()
            task?.cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        progress(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The temporary file is deleted when this method returns, so it must be moved now.
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            moveError = ModelStoreError.downloadFailed(file: fileName, reason: "HTTP \(http.statusCode)")
            return
        }

        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            moveError = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        session.finishTasksAndInvalidate()

        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()

        if let error = error as? URLError, error.code == .cancelled {
            continuation?.resume(throwing: CancellationError())
        } else if let error {
            continuation?.resume(throwing: ModelStoreError.downloadFailed(file: fileName, reason: error.localizedDescription))
        } else if let moveError {
            continuation?.resume(throwing: moveError)
        } else {
            continuation?.resume()
        }
    }
}
