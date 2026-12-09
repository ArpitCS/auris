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
