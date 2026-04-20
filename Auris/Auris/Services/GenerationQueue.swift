import Combine
import Foundation

struct GenerationJob: Identifiable, Hashable {
    var id: UUID { chapterID }
    let chapterID: UUID
    let audiobookID: UUID
    var status: ChapterGenerationStatus
    var progress: Double
}

@MainActor
final class GenerationQueue: ObservableObject {
    static let shared = GenerationQueue()

    @Published var queue: [GenerationJob] = []
    @Published var isGenerating = false
    @Published var currentJobProgress: Double = 0

    private var processingTask: Task<Void, Never>?
    private var cancelledChapterIDs: Set<UUID> = []
    private var voiceProfileByChapterID: [UUID: URL] = [:]

    private init() {}

    func enqueueChapters(_ chapters: [Chapter], of audiobook: Audiobook, voiceProfileURL: URL) {
        for chapter in chapters {
            guard !queue.contains(where: { $0.chapterID == chapter.id && $0.status == .pending }) else {
                continue
            }

            let job = GenerationJob(
                chapterID: chapter.id,
                audiobookID: audiobook.id,
                status: .pending,
                progress: 0
            )
            queue.append(job)
            voiceProfileByChapterID[chapter.id] = voiceProfileURL
        }

        startProcessingIfNeeded()
    }

    func cancelAll() {
        cancelledChapterIDs.formUnion(
            queue
                .filter { $0.status == .pending || $0.status == .generating }
                .map(\.chapterID)
        )

        for index in queue.indices {
            if queue[index].status == .pending || queue[index].status == .generating {
                queue[index].status = .failed
                queue[index].progress = 0
            }
        }

        isGenerating = false
        currentJobProgress = 0

        TTSEngine.shared.cancelCurrentGeneration()
        processingTask?.cancel()
        processingTask = nil
    }

    func cancelJob(chapterID: UUID) {
        cancelledChapterIDs.insert(chapterID)

        if let index = queue.firstIndex(where: { $0.chapterID == chapterID }) {
            if queue[index].status == .pending || queue[index].status == .generating {
                queue[index].status = .failed
                queue[index].progress = 0
            }
        }

        if queue.contains(where: { $0.chapterID == chapterID && $0.status == .generating }) {
            TTSEngine.shared.cancelCurrentGeneration()
        }
    }

    private func startProcessingIfNeeded() {
        guard processingTask == nil else {
            return
        }

        processingTask = Task { [weak self] in
            await self?.processQueue()
        }
    }

    private func processQueue() async {
        isGenerating = true

        while !Task.isCancelled {
            guard let job = nextPendingJob() else {
                break
            }

            if cancelledChapterIDs.contains(job.chapterID) {
                markJob(chapterID: job.chapterID, status: .failed, progress: 0)
                continue
            }

            markJob(chapterID: job.chapterID, status: .generating, progress: 0)
            currentJobProgress = 0

            do {
                try Task.checkCancellation()
                let duration = try await generateForJob(job)
                try Task.checkCancellation()
                completeJob(job, duration: duration)
            } catch is CancellationError {
                markJob(chapterID: job.chapterID, status: .failed, progress: 0)
                updateChapterStatus(
                    audiobookID: job.audiobookID,
                    chapterID: job.chapterID,
                    status: .failed,
                    audioFileURL: nil,
                    durationSeconds: nil,
                    generatedAt: nil
                )
            } catch {
                markJob(chapterID: job.chapterID, status: .failed, progress: 0)
                updateChapterStatus(
                    audiobookID: job.audiobookID,
                    chapterID: job.chapterID,
                    status: .failed,
                    audioFileURL: nil,
                    durationSeconds: nil,
                    generatedAt: nil
                )
            }
        }

        isGenerating = false
        currentJobProgress = 0
        processingTask = nil
    }

    private func generateForJob(_ job: GenerationJob) async throws -> Double {
        guard
            let audiobook = DataStore.shared.audiobooks.first(where: { $0.id == job.audiobookID }),
            let chapter = audiobook.chapters.first(where: { $0.id == job.chapterID }),
            let voiceProfileURL = voiceProfileByChapterID[job.chapterID]
        else {
            throw GenerationQueueError.jobContextMissing
        }

        let chapterDirectory = DataStore.shared.chapterAudioDirectory(for: audiobook.id)
        try FileManager.default.createDirectory(at: chapterDirectory, withIntermediateDirectories: true)
        let outputURL = chapterDirectory.appendingPathComponent("\(chapter.id.uuidString).wav")

        return try await TTSEngine.shared.generateAudio(
            for: chapter.rawText,
            voiceProfileURL: voiceProfileURL,
            outputURL: outputURL,
            progressHandler: { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.markJob(chapterID: chapter.id, status: .generating, progress: progress)
                    self?.currentJobProgress = progress
                }
            }
        )
    }

    private func completeJob(_ job: GenerationJob, duration: Double) {
        let outputURL = DataStore.shared
            .chapterAudioDirectory(for: job.audiobookID)
            .appendingPathComponent("\(job.chapterID.uuidString).wav")

        markJob(chapterID: job.chapterID, status: .completed, progress: 1)
        updateChapterStatus(
            audiobookID: job.audiobookID,
            chapterID: job.chapterID,
            status: .completed,
            audioFileURL: outputURL,
            durationSeconds: duration,
            generatedAt: Date()
        )
        cancelledChapterIDs.remove(job.chapterID)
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
            voiceProfileID: audiobook.voiceProfileID,
            createdAt: audiobook.createdAt,
            lastOpenedAt: audiobook.lastOpenedAt
        )

        DataStore.shared.updateAudiobook(updatedBook)
    }

    private func nextPendingJob() -> GenerationJob? {
        queue.first(where: { $0.status == .pending })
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
            return "Missing audiobook/chapter/voice profile context for queued generation job"
        }
    }
}
