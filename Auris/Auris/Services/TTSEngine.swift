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

	/// Indicates whether the model cache exists on disk.
	@Published private(set) var isModelInstalled = false

	private let worker = TTSEngineWorker()
	private var currentGenerationTask: Task<Double, Error>?

	private static let modelCacheFolderName = "models--lucasnewman--f5-tts-mlx"

	private init() {
		refreshModelStatus()
	}

	/// Downloads and loads the model with progress reporting, mirroring Glosik's approach.
	func downloadAndLoadModel(
		downloadProgress: (@Sendable (Progress) -> Void)? = nil
	) async throws {
		modelState = .loading
		do {
			try await worker.loadModel(downloadProgress: downloadProgress)
			modelState = .ready
			refreshModelStatus()
		} catch {
			modelState = .error(error.localizedDescription)
			throw error
		}
	}

	func loadModel() async throws {
		guard modelState != .ready else {
			return
		}

		modelState = .loading
		do {
			try await worker.loadModel(downloadProgress: nil)
			modelState = .ready
			refreshModelStatus()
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

	/// Recomputes model install state by scanning HuggingFace hub cache directories.
	func refreshModelStatus() {
		let directories = existingModelCacheDirectories()
		let totalBytes = directories.reduce(Int64(0)) { partial, directory in
			partial + directorySize(at: directory)
		}
		isModelInstalled = !directories.isEmpty && totalBytes > 0
	}

	private func existingModelCacheDirectories() -> [URL] {
		modelCacheCandidates().filter { directory in
			var isDirectory: ObjCBool = false
			return FileManager.default.fileExists(
				atPath: directory.path,
				isDirectory: &isDirectory
			) && isDirectory.boolValue
		}
	}

	private func modelCacheCandidates() -> [URL] {
		let fileManager = FileManager.default
		let homeURL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
		let roots = [
			fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first,
			fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
			fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first,
			homeURL,
		].compactMap { $0 }

		var unique = Set<String>()
		var results: [URL] = []
		for root in roots {
			let candidates = [
				root
					.appendingPathComponent("huggingface", isDirectory: true)
					.appendingPathComponent("hub", isDirectory: true)
					.appendingPathComponent(Self.modelCacheFolderName, isDirectory: true),
				root
					.appendingPathComponent(".cache", isDirectory: true)
					.appendingPathComponent("huggingface", isDirectory: true)
					.appendingPathComponent("hub", isDirectory: true)
					.appendingPathComponent(Self.modelCacheFolderName, isDirectory: true),
			]
			for candidate in candidates where unique.insert(candidate.path).inserted {
				results.append(candidate)
			}
		}
		return results
	}

	private func directorySize(at url: URL) -> Int64 {
		guard let enumerator = FileManager.default.enumerator(
			at: url,
			includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
			options: [.skipsHiddenFiles]
		) else {
			return 0
		}

		var total: Int64 = 0
		for case let fileURL as URL in enumerator {
			guard
				let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
				values.isRegularFile == true,
				let fileSize = values.fileSize
			else {
				continue
			}
			total += Int64(fileSize)
		}
		return total
	}
}

private actor TTSEngineWorker {
	private static let modelRepositoryID = "lucasnewman/f5-tts-mlx"

	private var f5tts: F5TTS?

	func loadModel(downloadProgress: (@Sendable (Progress) -> Void)?) async throws {
		if f5tts == nil {
			f5tts = try await F5TTS.fromPretrained(
				repoId: Self.modelRepositoryID,
				downloadProgress: downloadProgress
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
			try await loadModel(downloadProgress: nil)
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
