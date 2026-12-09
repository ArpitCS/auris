import Foundation

/// User-defined spoken replacements ("Hermione" → "Her my oh nee"), stored in UserDefaults.
nonisolated enum PronunciationStore {
    private static let key = "pronunciationDictionary"

    static func load() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    static func save(_ entries: [String: String]) {
        UserDefaults.standard.set(entries, forKey: key)
    }
}
