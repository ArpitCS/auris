import Foundation

enum ModelDownloadError: LocalizedError {
    case cannotResolveHost
    case notConnected
    case downloadFailed(String)

    var errorDescription: String? {
        switch self {
        case .cannotResolveHost:
            return "Could not resolve the model host. Check DNS, VPN, firewall, or network settings and try again."
        case .notConnected:
            return "No internet connection is available. Connect to the internet and retry."
        case .downloadFailed(let message):
            return message
        }
    }
}

struct ModelDownloadService {
    static let shared = ModelDownloadService()

    private let mirrors: [String] = [
        "https://huggingface.co",
        "https://hf.co"
    ]

    private let files: [String] = [
        "lucasnewman/f5-tts-mlx/resolve/main/config.json",
        "lucasnewman/f5-tts-mlx/resolve/main/model.safetensors",
        "lucasnewman/f5-tts-mlx/resolve/main/vocos/config.json",
        "lucasnewman/f5-tts-mlx/resolve/main/vocos/model.safetensors"
    ]

    private init() {}

    func downloadModel(
        to destinationDirectory: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        let totalWeight = Double(files.count)

        for (index, relativePath) in files.enumerated() {
            let localName = URL(fileURLWithPath: relativePath).lastPathComponent
            let localURL = destinationDirectory.appendingPathComponent(relativePath.replacingOccurrences(of: "lucasnewman/f5-tts-mlx/resolve/main/", with: ""))
            try fileManager.createDirectory(at: localURL.deletingLastPathComponent(), withIntermediateDirectories: true)

            let candidateURLs = mirrors.compactMap { base in
                URL(string: "\(base)/\(relativePath)")
            }

            try await downloadSingleFile(
                candidates: candidateURLs,
                to: localURL,
                onProgress: { fileProgress in
                    let combined = (Double(index) + fileProgress) / totalWeight
                    onProgress(min(max(combined, 0), 1))
                }
            )

            // Basic integrity guard to avoid persisting empty files from failed mirrors.
            if let attributes = try? fileManager.attributesOfItem(atPath: localURL.path),
                (attributes[.size] as? NSNumber)?.intValue == 0
            {
                throw ModelDownloadError.downloadFailed("Downloaded file \(localName) is empty.")
            }
        }

        onProgress(1)
    }

    func displayMessage(for error: Error) -> String {
        if let modelError = error as? ModelDownloadError {
            return modelError.errorDescription ?? "Model download failed."
        }

        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotFindHost, .dnsLookupFailed:
                return ModelDownloadError.cannotResolveHost.errorDescription ?? "Model host could not be resolved."
            case .notConnectedToInternet, .networkConnectionLost:
                return ModelDownloadError.notConnected.errorDescription ?? "No internet connection."
            default:
                return "Download failed: \(urlError.localizedDescription)"
            }
        }

        return "Download failed: \(error.localizedDescription)"
    }

    private func downloadSingleFile(
        candidates: [URL],
        to localURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        var lastError: Error?

        for candidate in candidates {
            do {
                let tempURL = try await fetchTempFile(from: candidate, onProgress: onProgress)
                let fileManager = FileManager.default
                if fileManager.fileExists(atPath: localURL.path) {
                    try fileManager.removeItem(at: localURL)
                }
                try fileManager.moveItem(at: tempURL, to: localURL)
                return
            } catch {
                lastError = error
            }
        }

        if let urlError = lastError as? URLError {
            switch urlError.code {
            case .cannotFindHost, .dnsLookupFailed:
                throw ModelDownloadError.cannotResolveHost
            case .notConnectedToInternet, .networkConnectionLost:
                throw ModelDownloadError.notConnected
            default:
                throw urlError
            }
        }

        throw lastError ?? ModelDownloadError.downloadFailed("Unknown model download error")
    }

    private func fetchTempFile(
        from remoteURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let delegate = URLSessionProgressDelegate(onProgress: onProgress)
        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = true
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)

        defer {
            session.invalidateAndCancel()
        }

        return try await withCheckedThrowingContinuation { continuation in
            delegate.onFinish = { result in
                continuation.resume(with: result)
            }

            let task = session.downloadTask(with: remoteURL)
            task.resume()
        }
    }
}

private final class URLSessionProgressDelegate: NSObject, URLSessionDownloadDelegate {
    let onProgress: @Sendable (Double) -> Void
    var onFinish: ((Result<URL, Error>) -> Void)?

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        onProgress(min(max(fraction, 0), 1))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        onFinish?(.success(location))
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        if let error {
            onFinish?(.failure(error))
        }
    }
}
