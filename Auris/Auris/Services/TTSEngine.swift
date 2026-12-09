import Combine
import Foundation
import os

enum ModelState: Hashable {
    case notLoaded
    case downloading
    case loading
    case ready
    case error(String)
}

enum TTSEngineError: LocalizedError {
    case cancelled
    case busy

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Generation was cancelled"
        case .busy:
            return "The model is already being downloaded or loaded."
        }
    }
}

/// Main-actor facade over the on-device speech engine: install state, download, and generation.
/// Views observe this object; the heavy work happens in `KokoroEngine` / `KokoroModelStore`.
@MainActor
final class TTSEngine: ObservableObject {
    static let shared = TTSEngine()

    /// Approximate download size shown before downloading (config + weights + English voices).
    static let approximateDownloadMB = 340

    @Published private(set) var modelState: ModelState = .notLoaded
    @Published private(set) var isModelInstalled = false
    /// 0...1 while the model is downloading, otherwise nil. Drives the toolbar activity indicator.
    @Published private(set) var downloadFraction: Double?

    private let engine = KokoroEngine()
    private let logger = Logger(subsystem: "com.arpit.Auris", category: "TTSEngine")

    private init() {
        refreshModelStatus()
    }

    /// Downloads the model if needed, then loads it into memory.
    /// - Parameter downloadProgress: receives byte-based `Progress` (completed / total bytes).
    func downloadAndLoadModel(
        downloadProgress: (@Sendable (Progress) -> Void)? = nil
    ) async throws {
        guard modelState != .downloading, modelState != .loading else {
            throw TTSEngineError.busy
        }

        do {
            if !KokoroModelStore.isInstalled() {
                modelState = .downloading
                defer { downloadFraction = nil }
                downloadFraction = 0
                try await KokoroModelStore.install { [weak self] completed, total in
                    if total > 0 {
                        let fraction = Double(completed) / Double(total)
                        Task { @MainActor [weak self] in
                            guard let self, self.modelState == .downloading else { return }
                            self.downloadFraction = fraction
                        }
                    }
                    guard let downloadProgress else { return }
                    let progress = Progress(totalUnitCount: total)
                    progress.completedUnitCount = completed
                    downloadProgress(progress)
                }
            }
            refreshModelStatus()

            modelState = .loading
            try await engine.load()
            modelState = .ready
        } catch is CancellationError {
            modelState = .notLoaded
            refreshModelStatus()
            throw TTSEngineError.cancelled
        } catch {
            logger.error("Model setup failed: \(error.localizedDescription, privacy: .public)")
            modelState = .error(error.localizedDescription)
            refreshModelStatus()
            throw error
        }
    }

    /// Loads an already-installed model into memory.
    func loadModel() async throws {
        guard modelState != .ready else { return }
        guard modelState != .downloading, modelState != .loading else {
            throw TTSEngineError.busy
        }

        modelState = .loading
        do {
            try await engine.load()
            modelState = .ready
        } catch {
            modelState = .error(error.localizedDescription)
            throw error
        }
    }

    /// Renders `text` to `outputURL` (`.m4a`). Returns the duration of the generated audio in seconds.
    func generateAudio(
        for text: String,
        voiceID: String,
        outputURL: URL,
        progressHandler: @escaping @Sendable (Double) -> Void
    ) async throws -> Double {
        if modelState != .ready {
            try await loadModel()
        }

        do {
            return try await engine.render(
                text: text,
                voiceID: voiceID,
                outputURL: outputURL,
                pronunciations: PronunciationStore.load(),
                progress: progressHandler
            )
        } catch is CancellationError {
            throw TTSEngineError.cancelled
        }
    }

    /// Returns a short cached sample of `voiceID`, generating it on first request.
    func previewURL(for voiceID: String) async throws -> URL {
        let directory = FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Auris", isDirectory: true)
            .appendingPathComponent("voice-previews", isDirectory: true)
        let url = directory.appendingPathComponent("\(voiceID).m4a")

        if FileManager.default.fileExists(atPath: url.path) {
            return url
        }

        _ = try await generateAudio(
            for: "It was a bright cold day in April, and the clocks were striking thirteen.",
            voiceID: voiceID,
            outputURL: url,
            progressHandler: { _ in }
        )
        return url
    }

    func deleteModel() async throws {
        await engine.unload()
        try KokoroModelStore.remove()
        modelState = .notLoaded
        refreshModelStatus()
    }

    func refreshModelStatus() {
        isModelInstalled = KokoroModelStore.isInstalled()
    }
}
