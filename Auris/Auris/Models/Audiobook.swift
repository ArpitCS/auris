import Foundation

struct Audiobook: Codable, Identifiable, Hashable {
    let id: UUID
    let title: String
    let author: String
    let coverColor: String
    let coverImageURL: URL?
    let sourceFileURL: URL
    let chapters: [Chapter]
    /// Kokoro voice id for this book; `nil` means use the default voice from Settings.
    let voiceID: String?
    let createdAt: Date
    let lastOpenedAt: Date?

    var totalDurationSeconds: Double {
        chapters.reduce(0) { total, chapter in
            total + (chapter.durationSeconds ?? 0)
        }
    }
}
