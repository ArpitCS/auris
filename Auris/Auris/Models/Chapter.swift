import Foundation

nonisolated enum ChapterGenerationStatus: String, Codable, Hashable {
    case pending
    case generating
    case completed
    case failed
}

nonisolated struct Chapter: Codable, Identifiable, Hashable {
    let id: UUID
    let audiobookID: UUID
    let index: Int
    let title: String
    let rawText: String
    let audioFileURL: URL?
    let durationSeconds: Double?
    let generationStatus: ChapterGenerationStatus
    let generatedAt: Date?
}

extension Chapter {
    /// A copy whose audio path points into the current app data folder.
    func rebasingPaths() -> Chapter {
        Chapter(
            id: id,
            audiobookID: audiobookID,
            index: index,
            title: title,
            rawText: rawText,
            audioFileURL: audioFileURL.map(Persistence.rebased),
            durationSeconds: durationSeconds,
            generationStatus: generationStatus,
            generatedAt: generatedAt
        )
    }
}
