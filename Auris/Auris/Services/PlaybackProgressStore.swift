import Foundation

/// Remembers where the listener stopped in each book (chapter + position), in UserDefaults.
nonisolated enum PlaybackProgressStore {
    struct Position: Equatable {
        let chapterID: UUID
        let seconds: Double
    }

    private static func key(_ bookID: UUID) -> String { "playbackPosition.\(bookID.uuidString)" }

    static func save(bookID: UUID, chapterID: UUID, seconds: Double) {
        UserDefaults.standard.set(
            ["chapter": chapterID.uuidString, "seconds": max(seconds, 0)] as [String: Any],
            forKey: key(bookID)
        )
    }

    static func load(bookID: UUID) -> Position? {
        guard let dict = UserDefaults.standard.dictionary(forKey: key(bookID)),
            let string = dict["chapter"] as? String, let id = UUID(uuidString: string),
            let seconds = dict["seconds"] as? Double
        else { return nil }
        return Position(chapterID: id, seconds: seconds)
    }

    static func clear(bookID: UUID) {
        UserDefaults.standard.removeObject(forKey: key(bookID))
    }
}
