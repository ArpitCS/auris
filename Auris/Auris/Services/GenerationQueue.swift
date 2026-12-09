import Combine
import Foundation
import os

struct GenerationJob: Identifiable, Hashable, Codable {
    var id: UUID { chapterID }
    let chapterID: UUID
    let audiobookID: UUID
    let voiceID: String
    var status: ChapterGenerationStatus
    var progress: Double
    var errorMessage: String?
}

/// Serial queue that renders one chapter at a time.
///
/// Cancelled jobs are removed from the queue (the chapter keeps its previous state); jobs that fail
/// stay in the queue with `errorMessage` set so the UI can show why, and can be re-enqueued to retry.
@MainActor
final class GenerationQueue: ObservableObject {
    static let shared = GenerationQueue()

    @Published var queue: [GenerationJob] = [] {
        didSet { persistQueue() }
    }
    /// Jobs that were pending when the app last quit; the UI offers to resume or discard them.
    @Published private(set) var interruptedJobs: [GenerationJob] = []
    @Published var isGenerating = false
    @Published var currentJobProgress: Double = 0

    private let logger = Logger(subsystem: "com.arpit.Auris", category: "GenerationQueue")

    private var processingTask: Task<Void, Never>?
    private var processingRunID: UUID?
    private var currentGeneration: (chapterID: UUID, task: Task<Double, Error>)?

    private init() {
        restoreInterruptedJobs()
    }

    // MARK: - Crash-safe persistence

    private static var queueFileURL: URL {
        Persistence.appSupportDirectory.appendingPathComponent("generation-queue.json")
    }

    private func persistQueue() {
        let jobs = interruptedJobs + queue.filter { $0.status == .pending || $0.status == .generating }
        let url = Self.queueFileURL
        if jobs.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let stored = jobs.map { job -> GenerationJob in
            var copy = job
            copy.status = .pending
            copy.progress = 0
            return copy
        }
        if let data = try? JSONEncoder().encode(stored) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func restoreInterruptedJobs() {
        // Half-written renders from a crash are hidden temp files next to the chapter audio.
        let chaptersDirectory = Persistence.audioCacheDirectory.appendingPathComponent("chapters", isDirectory: true)
        if let enumerator = FileManager.default.enumerator(at: chaptersDirectory, includingPropertiesForKeys: nil) {
            for case let url as URL in enumerator where url.lastPathComponent.hasPrefix(".") && url.pathExtension == "m4a" {
                try? FileManager.default.removeItem(at: url)
            }
        }

        guard let data = try? Data(contentsOf: Self.queueFileURL),
            let jobs = try? JSONDecoder().decode([GenerationJob].self, from: data)
        else { return }

        interruptedJobs = jobs.filter { job in
            guard let book = DataStore.shared.audiobooks.first(where: { $0.id == job.audiobookID }),
                let chapter = book.chapters.first(where: { $0.id == job.chapterID })
            else { return false }
            return chapter.generationStatus != .completed
        }
        logger.info("Found \(self.interruptedJobs.count) interrupted generation jobs")
    }

    func resumeInterrupted() {
        let jobs = interruptedJobs
        interruptedJobs = []
        for job in jobs where !queue.contains(where: { $0.chapterID == job.chapterID }) {
            queue.append(job)
        }
        startProcessingIfNeeded()
    }

    func discardInterrupted() {
        interruptedJobs = []
        persistQueue()
    }

    func enqueueChapters(_ chapters: [Chapter], of audiobook: Audiobook, voiceID: String) {
        for chapter in chapters {
            if queue.contains(where: {
                $0.chapterID == chapter.id && ($0.status == .pending || $0.status == .generating)
            }) {
                continue
            }

            // Drop any finished/failed entry so a retry starts clean.
            queue.removeAll { $0.chapterID == chapter.id }
            queue.append(
                GenerationJob(
                    chapterID: chapter.id,
                    audiobookID: audiobook.id,
                    voiceID: voiceID,
                    status: .pending,
                    progress: 0,
                    errorMessage: nil
                )
            )
        }

        startProcessingIfNeeded()
    }

    /// Re-enqueues a failed chapter using the voice it was originally queued with.
    func retry(chapterID: UUID) {
        guard let job = queue.first(where: { $0.chapterID == chapterID && $0.status == .failed }),
            let book = DataStore.shared.audiobooks.first(where: { $0.id == job.audiobookID }),
            let chapter = book.chapters.first(where: { $0.id == chapterID })
        else { return }
        enqueueChapters([chapter], of: book, voiceID: job.voiceID)
    }

    func cancelAll() {
        queue.removeAll { $0.status == .pending || $0.status == .generating }
        currentGeneration?.task.cancel()
        processingTask?.cancel()
        processingTask = nil
        processingRunID = nil
        isGenerating = false
        currentJobProgress = 0
    }

    func cancelJob(chapterID: UUID) {
        guard let job = queue.first(where: { $0.chapterID == chapterID }) else { return }

        switch job.status {
        case .pending:
            queue.removeAll { $0.chapterID == chapterID }
        case .generating:
            // The processing loop removes the job once the cancelled render unwinds.
            if currentGeneration?.chapterID == chapterID {
                currentGeneration?.task.cancel()
            }
        case .completed, .failed:
            break
        }
    }

    // MARK: - Processing

    private func startProcessingIfNeeded() {
        guard processingTask == nil else { return }

        let runID = UUID()
        processingRunID = runID
        isGenerating = true
        processingTask = Task { [weak self] in
            await self?.processQueue(runID: runID)
        }
    }

    private func processQueue(runID: UUID) async {
        while !Task.isCancelled, let job = queue.first(where: { $0.status == .pending }) {
            markJob(chapterID: job.chapterID, status: .generating, progress: 0)
            currentJobProgress = 0

            do {
                let result = try await generateForJob(job)
                completeJob(job, outputURL: result.outputURL, durationSeconds: result.durationSeconds)
            } catch is CancellationError {
                queue.removeAll { $0.chapterID == job.chapterID }
            } catch TTSEngineError.cancelled {
                queue.removeAll { $0.chapterID == job.chapterID }
            } catch {
                failJob(job, error: error)
            }
        }

        // A newer run may have started after cancelAll(); only the current run resets shared state.
        guard processingRunID == runID else { return }
        queue.removeAll { $0.status == .completed }
        isGenerating = false
        currentJobProgress = 0
        processingTask = nil
        processingRunID = nil
    }

    private func generateForJob(_ job: GenerationJob) async throws -> (outputURL: URL, durationSeconds: Double) {
        guard
            let audiobook = DataStore.shared.audiobooks.first(where: { $0.id == job.audiobookID }),
            let chapter = audiobook.chapters.first(where: { $0.id == job.chapterID })
        else {
            throw GenerationQueueError.jobContextMissing
        }

        let outputURL = DataStore.shared
            .chapterAudioDirectory(for: audiobook.id)
            .appendingPathComponent("\(chapter.id.uuidString).m4a")

        let chapterID = chapter.id
        let progressHandler: @Sendable (Double) -> Void = { [weak self] progress in
            Task { @MainActor [weak self] in
                self?.markJob(chapterID: chapterID, status: .generating, progress: progress)
                self?.currentJobProgress = progress
            }
        }
        let task = Task { @MainActor in
            try await TTSEngine.shared.generateAudio(
                for: chapter.rawText,
                voiceID: job.voiceID,
                outputURL: outputURL,
                progressHandler: progressHandler
            )
        }
        currentGeneration = (chapterID, task)
        defer { currentGeneration = nil }

        let duration = try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }

        return (outputURL, duration)
    }

    private func completeJob(_ job: GenerationJob, outputURL: URL, durationSeconds: Double) {
        markJob(chapterID: job.chapterID, status: .completed, progress: 1)
        updateChapterStatus(
            audiobookID: job.audiobookID,
            chapterID: job.chapterID,
            status: .completed,
            audioFileURL: outputURL,
            durationSeconds: durationSeconds,
            generatedAt: Date()
        )
    }

    private func failJob(_ job: GenerationJob, error: Error) {
        logger.error("Chapter \(job.chapterID, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")

        if let index = queue.firstIndex(where: { $0.chapterID == job.chapterID }) {
            queue[index].status = .failed
            queue[index].progress = 0
            queue[index].errorMessage = error.localizedDescription
        }

        updateChapterStatus(
            audiobookID: job.audiobookID,
            chapterID: job.chapterID,
            status: .failed,
            audioFileURL: nil,
            durationSeconds: nil,
            generatedAt: nil
        )
        ToastManager.shared.showToast(
            message: "Generation failed: \(error.localizedDescription)",
            style: .error
        )
    }

    private func updateChapterStatus(
        audiobookID: UUID,
        chapterID: UUID,
        status: ChapterGenerationStatus,
        audioFileURL: URL?,
        durationSeconds: Double?,
        generatedAt: Date?
    ) {
        guard let audiobook = DataStore.shared.audiobooks.first(where: { $0.id == audiobookID }) else {
            return
        }

        let updatedChapters = audiobook.chapters.map { chapter in
            guard chapter.id == chapterID else {
                return chapter
            }

            return Chapter(
                id: chapter.id,
                audiobookID: chapter.audiobookID,
                index: chapter.index,
                title: chapter.title,
                rawText: chapter.rawText,
                audioFileURL: audioFileURL,
                durationSeconds: durationSeconds,
                generationStatus: status,
                generatedAt: generatedAt
            )
        }

        let updatedBook = Audiobook(
            id: audiobook.id,
            title: audiobook.title,
            author: audiobook.author,
            coverColor: audiobook.coverColor,
            coverImageURL: audiobook.coverImageURL,
            sourceFileURL: audiobook.sourceFileURL,
            chapters: updatedChapters,
            voiceID: audiobook.voiceID,
            createdAt: audiobook.createdAt,
            lastOpenedAt: audiobook.lastOpenedAt
        )

        DataStore.shared.updateAudiobook(updatedBook)
    }

    private func markJob(chapterID: UUID, status: ChapterGenerationStatus, progress: Double) {
        guard let index = queue.firstIndex(where: { $0.chapterID == chapterID }) else {
            return
        }

        queue[index].status = status
        queue[index].progress = min(max(progress, 0), 1)
    }
}

private enum GenerationQueueError: LocalizedError {
    case jobContextMissing

    var errorDescription: String? {
        switch self {
        case .jobContextMissing:
            return "The book or chapter for this job no longer exists."
        }
    }
}
