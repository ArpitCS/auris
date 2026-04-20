import Foundation
@preconcurrency import F5TTS
@preconcurrency import MLX
import Vocos
import Combine

enum ModelState: Hashable {
	case notLoaded
	case loading
	case ready
	case error(String)
}

enum TTSEngineError: LocalizedError {
	case cancelled

	var errorDescription: String? {
		switch self {
		case .cancelled:
			return "Generation was cancelled"
		}
	}
}

@MainActor
final class TTSEngine: ObservableObject {
	static let shared = TTSEngine()

	@Published var modelState: ModelState = .notLoaded

	private let worker = TTSEngineWorker()
	private var currentGenerationTask: Task<Double, Error>?

	private init() {}

	func loadModel() async throws {
		guard modelState != .ready else {
			return
		}

		modelState = .loading
		do {
			try await worker.loadModel()
			modelState = .ready
		} catch {
			modelState = .error(error.localizedDescription)
			throw error
		}
	}

	func generateAudio(
		for text: String,
		voiceProfileURL: URL,
		outputURL: URL
	) async throws -> Double {
		try await generateAudio(
			for: text,
			voiceProfileURL: voiceProfileURL,
			outputURL: outputURL,
			progressHandler: { _ in }
		)
	}

	func generateAudio(
		for text: String,
		voiceProfileURL: URL,
		outputURL: URL,
		progressHandler: @escaping @Sendable (Double) -> Void
	) async throws -> Double {
		if modelState != .ready {
			try await loadModel()
		}

		let task = Task {
			try await worker.generateAudio(
				text: text,
				voiceProfileURL: voiceProfileURL,
				outputURL: outputURL,
				progressHandler: progressHandler
			)
		}

		currentGenerationTask = task
		defer { currentGenerationTask = nil }

		do {
			return try await task.value
		} catch {
			if error is CancellationError {
				throw TTSEngineError.cancelled
			}
			throw error
		}
	}

	func cancelCurrentGeneration() {
		currentGenerationTask?.cancel()
	}
}

private actor TTSEngineWorker {
	private static let modelRepositoryID = "lucasnewman/f5-tts-mlx"

	private var f5tts: F5TTS?

	func loadModel() async throws {
		if f5tts == nil {
			f5tts = try await F5TTS.fromPretrained(
				repoId: Self.modelRepositoryID,
				downloadProgress: nil
			)
		}

		try Task.checkCancellation()

		// One tiny generation pass to warm up model execution paths.
		let _ = try await f5tts?.generate(
			text: "Hi.",
			progressHandler: { _ in }
		)
	}

	func generateAudio(
		text: String,
		voiceProfileURL: URL,
		outputURL: URL,
		progressHandler: @escaping @Sendable (Double) -> Void
	) async throws -> Double {
		if f5tts == nil {
			try await loadModel()
		}

		try Task.checkCancellation()

		let startTime = CFAbsoluteTimeGetCurrent()

		let audio = try await f5tts?.generate(
			text: text,
			referenceAudioURL: voiceProfileURL,
			progressHandler: { progress in
				progressHandler(progress)
			}
		) ?? MLXArray()

		try Task.checkCancellation()

		let parentDirectory = outputURL.deletingLastPathComponent()
		try FileManager.default.createDirectory(
			at: parentDirectory,
			withIntermediateDirectories: true
		)

		try AudioUtilities.saveAudioFile(url: outputURL, samples: audio)

		try Task.checkCancellation()
		return CFAbsoluteTimeGetCurrent() - startTime
	}
}
