import Foundation

/// Pure edit operations on a book's chapter list. Operations that change a chapter's text return
/// the audio files that became stale so the caller can delete them.
nonisolated enum ChapterEditing {
    struct Result {
        var chapters: [Chapter]
        var staleAudio: [URL] = []
    }

    static func paragraphs(of text: String) -> [String] {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func rename(_ id: UUID, to title: String, in chapters: [Chapter]) -> Result {
        Result(chapters: chapters.map { $0.id == id ? $0.with(title: title) : $0 })
    }

    static func delete(_ id: UUID, from chapters: [Chapter]) -> Result {
        let stale = chapters.filter { $0.id == id }.compactMap(\.audioFileURL)
        return Result(chapters: reindexed(chapters.filter { $0.id != id }), staleAudio: stale)
    }

    /// Merges the chapter with the one after it; the result keeps the first chapter's title and id.
    static func mergeWithNext(_ id: UUID, in chapters: [Chapter]) -> Result {
        guard let i = chapters.firstIndex(where: { $0.id == id }), i + 1 < chapters.count else {
            return Result(chapters: chapters)
        }
        let first = chapters[i], second = chapters[i + 1]
        let merged = first.with(rawText: first.rawText + "\n\n" + second.rawText).resettingAudio()
        var result = chapters
        result.replaceSubrange(i...(i + 1), with: [merged])
        return Result(chapters: reindexed(result), staleAudio: [first, second].compactMap(\.audioFileURL))
    }

    /// Splits so that paragraph `paragraphIndex` (1...) starts a new chapter.
    static func split(_ id: UUID, atParagraph paragraphIndex: Int, in chapters: [Chapter]) -> Result {
        guard let i = chapters.firstIndex(where: { $0.id == id }) else { return Result(chapters: chapters) }
        let chapter = chapters[i]
        let parts = paragraphs(of: chapter.rawText)
        guard paragraphIndex > 0, paragraphIndex < parts.count else { return Result(chapters: chapters) }

        let head = chapter.with(rawText: parts[..<paragraphIndex].joined(separator: "\n\n")).resettingAudio()
        let tail = Chapter(
            id: UUID(), audiobookID: chapter.audiobookID, index: 0,
            title: chapter.title + " (continued)",
            rawText: parts[paragraphIndex...].joined(separator: "\n\n"),
            audioFileURL: nil, durationSeconds: nil, generationStatus: .pending, generatedAt: nil
        )
        var result = chapters
        result.replaceSubrange(i...i, with: [head, tail])
        return Result(chapters: reindexed(result), staleAudio: chapter.audioFileURL.map { [$0] } ?? [])
    }

    static func reindexed(_ chapters: [Chapter]) -> [Chapter] {
        chapters.enumerated().map { $1.with(index: $0) }
    }
}

extension Chapter {
    nonisolated func with(title: String? = nil, rawText: String? = nil, index: Int? = nil) -> Chapter {
        Chapter(
            id: id, audiobookID: audiobookID, index: index ?? self.index,
            title: title ?? self.title, rawText: rawText ?? self.rawText,
            audioFileURL: audioFileURL, durationSeconds: durationSeconds,
            generationStatus: generationStatus, generatedAt: generatedAt
        )
    }

    nonisolated func resettingAudio() -> Chapter {
        Chapter(
            id: id, audiobookID: audiobookID, index: index, title: title, rawText: rawText,
            audioFileURL: nil, durationSeconds: nil, generationStatus: .pending, generatedAt: nil
        )
    }
}
