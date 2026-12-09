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

extension Audiobook {
    /// A copy whose cover and chapter audio paths point into the current app data folder.
    func rebasingPaths() -> Audiobook {
        Audiobook(
            id: id,
            title: title,
            author: author,
            coverColor: coverColor,
            coverImageURL: coverImageURL.map(Persistence.rebased),
            sourceFileURL: sourceFileURL,
            chapters: chapters.map { $0.rebasingPaths() },
            voiceID: voiceID,
            createdAt: createdAt,
            lastOpenedAt: lastOpenedAt
        )
    }
}
