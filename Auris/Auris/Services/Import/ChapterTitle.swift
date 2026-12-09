import Foundation

/// Heuristics for cleaning chapter titles and recognising front/back matter.
nonisolated enum ChapterTitle {
    private static let romanPattern = "M{0,3}(?:CM|CD|D?C{0,3})(?:XC|XL|L?X{0,3})(?:IX|IV|V?I{0,3})"
    private static let labelRegex = try? NSRegularExpression(
        pattern: #"(?i)\b(chapter|part|book|section)\s*(\d+|"# + romanPattern + #")\b\.?"#
    )
    private static let bareNumeralRegex = try? NSRegularExpression(pattern: "^(?:\\d+|\(romanPattern))\\.?$", options: [.caseInsensitive])
    private static let chapterLikeRegex = try? NSRegularExpression(
        pattern: #"(?i)^(chapter|part|book|prologue|epilogue|preface|foreword|introduction|section|canto|act|scene|letter)\b"#
    )
    private static let frontBackRegex = try? NSRegularExpression(
        pattern: #"(?i)^(title\s*page|titlepage|half\s*title|cover|imprint|colophon|copyright|uncopyright|contents|table of contents|toc|about the (author|publisher)|also by|endnotes|footnotes|the full project gutenberg|project gutenberg|license|licence|transcriber)"#
    )

    /// Returns a tidy display title: `"CHAPTER II."` -> `"Chapter II"`, `"IV"` -> `"Chapter IV"`.
    static func normalize(_ raw: String) -> String {
        var text = raw
            .replacingOccurrences(of: #"[\[\]]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let label = lastChapterLabel(in: text), !label.isAtStart {
            return label.formatted
        }

        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .:;,-–—"))
        guard !text.isEmpty else { return "" }

        if matches(bareNumeralRegex, text) {
            return "Chapter \(text.uppercased())"
        }

        if let label = lastChapterLabel(in: text), label.isAtStart, text.count == label.matchedLength {
            return label.formatted
        }

        let letters = text.filter(\.isLetter)
        if letters.count > 4, letters == letters.uppercased() {
            return text.split(separator: " ").map { word -> String in
                let token = String(word)
                if matches(bareNumeralRegex, token) { return token.uppercased() }
                return token.prefix(1).uppercased() + token.dropFirst().lowercased()
            }.joined(separator: " ")
        }

        return text
    }

    static func isChapterLike(_ title: String) -> Bool {
        matches(chapterLikeRegex, title) || matches(bareNumeralRegex, title)
    }

    static func isFrontOrBackMatter(_ title: String) -> Bool {
        matches(frontBackRegex, title.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: - Private

    private struct Label {
        let formatted: String
        let isAtStart: Bool
        let matchedLength: Int
    }

    /// Finds the last "Chapter N" style label; captions glued in front of a heading are ignored.
    private static func lastChapterLabel(in text: String) -> Label? {
        guard let regex = labelRegex else { return nil }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        guard let match = matches.last else { return nil }

        let kind = nsText.substring(with: match.range(at: 1)).lowercased().capitalized
        let number = nsText.substring(with: match.range(at: 2)).uppercased()
        return Label(
            formatted: "\(kind) \(number)",
            isAtStart: match.range.location == 0,
            matchedLength: match.range.length
        )
    }

    private static func matches(_ regex: NSRegularExpression?, _ text: String) -> Bool {
        guard let regex else { return false }
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }
}
