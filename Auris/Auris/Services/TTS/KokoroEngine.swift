import AVFoundation
import Foundation
import MLX
import MLXAudioTTS
import os

enum KokoroEngineError: LocalizedError {
    case modelNotInstalled
    case nothingToSpeak
    case outputWriteFailed(String)

    var errorDescription: String? {
        switch self {
        case .modelNotInstalled:
            return "The voice model is not installed. Download it from Settings first."
        case .nothingToSpeak:
            return "This chapter has no readable text."
        case .outputWriteFailed(let reason):
            return "Could not write the audio file: \(reason)"
        }
    }
}

/// Owns the loaded Kokoro model and renders chapter text to an AAC file.
///
/// Rendering is chunked (see `SpeechChunker`), checks for cancellation between chunks, and writes
/// to a temporary file that only replaces the destination once the whole chapter succeeded.
actor KokoroEngine {
    private static let logger = Logger(subsystem: "com.arpit.Auris", category: "KokoroEngine")

    private var model: KokoroModel?
    private let chunker = SpeechChunker()

    var isLoaded: Bool { model != nil }

    func load() async throws {
        guard model == nil else { return }
        guard KokoroModelStore.isInstalled() else {
            throw KokoroEngineError.modelNotInstalled
        }

        Self.logger.info("Loading Kokoro model")
        let started = Date()
        model = try await KokoroModel.fromModelDirectory(
            KokoroModelStore.directory,
            textProcessor: KokoroMultilingualProcessor()
        )
        Self.logger.info("Model loaded in \(Date().timeIntervalSince(started), format: .fixed(precision: 2))s")
    }

    func unload() {
        model = nil
    }

    /// Renders `text` to `outputURL` (an `.m4a` path) and returns the audio duration in seconds.
    func render(
        text: String,
        voiceID: String,
        outputURL: URL,
        pronunciations: [String: String] = [:],
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> Double {
        try await load()
        guard let model else { throw KokoroEngineError.modelNotInstalled }

        let chunks = chunker.chunks(from: SpeechNormalizer(pronunciations: pronunciations).normalize(text))
        guard !chunks.isEmpty else { throw KokoroEngineError.nothingToSpeak }

        let directory = outputURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let temporaryURL = directory.appendingPathComponent(".\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: temporaryURL) }

        let sampleRate = Double(model.sampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            throw KokoroEngineError.outputWriteFailed("unsupported audio format")
        }

        var totalFrames: AVAudioFramePosition = 0

        do {
            let file = try AVAudioFile(
                forWriting: temporaryURL,
                settings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: sampleRate,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderBitRateKey: 64_000,
                ]
            )

            let started = Date()
            for (index, chunk) in chunks.enumerated() {
                try Task.checkCancellation()

                let audio = try await model.generate(
                    text: chunk.text,
                    voice: voiceID,
                    refAudio: nil,
                    refText: nil,
                    language: nil,
                    generationParameters: model.defaultGenerationParameters
                )

                var samples = audio.asArray(Float.self)
                guard !samples.isEmpty else { continue }

                samples.append(contentsOf: [Float](repeating: 0, count: Int(sampleRate * chunk.pauseAfter)))
                try write(samples, to: file, format: format)
                totalFrames += AVAudioFramePosition(samples.count)

                progress(Double(index + 1) / Double(chunks.count))
            }

            Self.logger.info(
                "Rendered \(chunks.count) chunks (\(Double(totalFrames) / sampleRate, format: .fixed(precision: 1))s audio) in \(Date().timeIntervalSince(started), format: .fixed(precision: 1))s"
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as KokoroEngineError {
            throw error
        } catch {
            Self.logger.error("Render failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }

        guard totalFrames > 0 else { throw KokoroEngineError.nothingToSpeak }

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }
        try FileManager.default.moveItem(at: temporaryURL, to: outputURL)

        return Double(totalFrames) / sampleRate
    }

    private func write(_ samples: [Float], to file: AVAudioFile, format: AVAudioFormat) throws {
        let frameCount = AVAudioFrameCount(samples.count)
        guard
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
            let channel = buffer.floatChannelData?[0]
        else {
            throw KokoroEngineError.outputWriteFailed("could not allocate audio buffer")
        }

        buffer.frameLength = frameCount
        samples.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            channel.update(from: base, count: samples.count)
        }

        try file.write(from: buffer)
    }
}
