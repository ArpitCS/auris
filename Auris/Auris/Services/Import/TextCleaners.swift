import Foundation

/// Removes Project Gutenberg licence text and markup artefacts from plain-text books.
nonisolated enum GutenbergCleaner {
    struct Result {
        var text: String
        var title: String?
        var author: String?
    }

    static func clean(_ raw: String) -> Result {
        var text = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "")

        var title: String?
        var author: String?

        let startPattern = #"(?m)^\*\*\* ?START OF (?:THE|THIS) PROJECT GUTENBERG EBOOK[^\n]*\n"#
        let endPattern = #"(?m)^\*\*\* ?END OF (?:THE|THIS) PROJECT GUTENBERG EBOOK"#

        if let start = text.range(of: startPattern, options: .regularExpression) {
            let header = String(text[..<start.lowerBound].prefix(4000))
            title = firstCapture(in: header, pattern: #"(?m)^Title:\s*(.+?)\s*$"#)
            author = firstCapture(in: header, pattern: #"(?m)^Author:\s*(.+?)\s*$"#)
            text = String(text[start.upperBound...])
        }
        if let end = text.range(of: endPattern, options: .regularExpression) {
            text = String(text[..<end.lowerBound])
        }

        // Illustration placeholders, credits and page markers.
        text = removeBracketedNotes(in: text)
        text = text.replacingOccurrences(of: #"(?m)^\s*\{\d+\}\s*$"#, with: "", options: .regularExpression)
        // _italic_ markers.
        text = text.replacingOccurrences(of: "_", with: "")

        return Result(text: text, title: title, author: author)
    }

    /// Removes `[Illustration ...]`-style notes, including nested brackets. If the note wraps a chapter
    /// heading (`[Illustration: ...\n\nChapter I.]`), the heading is kept.
    private static func removeBracketedNotes(in text: String) -> String {
        let prefixes = ["illustration", "copyright", "frontispiece"]
        let headingRegex = try? NSRegularExpression(pattern: #"^\s*(chapter\s+(?:\d+|[ivxlcdm]+))\.?\s*$"#, options: .caseInsensitive)

        var result = ""
        var cursor = text.startIndex

        while let open = text.range(of: "[", range: cursor..<text.endIndex) {
            let lead = text[open.upperBound...].prefix(14).lowercased()
            guard prefixes.contains(where: { lead.hasPrefix($0) }) else {
                result += text[cursor..<open.upperBound]
                cursor = open.upperBound
                continue
            }

            var depth = 0
            var index = open.lowerBound
            var close: String.Index?
            while index < text.endIndex {
                if text[index] == "[" { depth += 1 }
                if text[index] == "]" {
                    depth -= 1
                    if depth == 0 { close = index; break }
                }
                index = text.index(after: index)
            }

            guard let close else {
                result += text[cursor..<open.upperBound]
                cursor = open.upperBound
                continue
            }

            result += text[cursor..<open.lowerBound]

            let inner = String(text[text.index(after: open.lowerBound)..<close])
            if let lastLine = inner.components(separatedBy: "\n").last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
                let headingRegex,
                headingRegex.firstMatch(in: lastLine, range: NSRange(location: 0, length: (lastLine as NSString).length)) != nil
            {
                result += "\n\n" + lastLine.trimmingCharacters(in: .whitespaces) + "\n"
            }

            cursor = text.index(after: close)
        }

        result += text[cursor...]
        return result
    }

    private static func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
            let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
            let range = Range(match.range(at: 1), in: text)
        else { return nil }
        let value = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

/// Removes page numbers and running headers/footers from text extracted page by page (PDF).
nonisolated enum PageTextCleaner {
    static func clean(pages: [String]) -> String {
        let pageLines = pages.map { $0.components(separatedBy: .newlines) }
        let edgeCount = 2

        func key(_ line: String) -> String {
            line.trimmingCharacters(in: .whitespaces)
                .lowercased()
                .replacingOccurrences(of: #"\d+"#, with: "#", options: .regularExpression)
        }

        func edgeIndexes(of lines: [String]) -> [Int] {
            let nonEmpty = lines.indices.filter { !lines[$0].trimmingCharacters(in: .whitespaces).isEmpty }
            return Array(nonEmpty.prefix(edgeCount)) + Array(nonEmpty.suffix(edgeCount))
        }

        // Lines that repeat near the page edges on many pages are running headers/footers.
        var frequency: [String: Int] = [:]
        for lines in pageLines {
            for key in Set(edgeIndexes(of: lines).map { key(lines[$0]) }) {
                frequency[key, default: 0] += 1
            }
        }
        let threshold = max(3, Int(Double(pages.count) * 0.4))
        let repeated = Set(frequency.filter { pages.count >= 4 && $0.value >= threshold }.keys)

        let pageNumber = try? NSRegularExpression(pattern: #"^\s*(?:page\s+)?(?:\d{1,4}|[ivxlc]{1,6})\s*$"#, options: .caseInsensitive)

        var cleanedPages: [String] = []
        for lines in pageLines {
            let edges = Set(edgeIndexes(of: lines))
            var kept: [String] = []
            for (index, line) in lines.enumerated() {
                if edges.contains(index) {
                    let isPageNumber = pageNumber?.firstMatch(
                        in: line, range: NSRange(location: 0, length: (line as NSString).length)
                    ) != nil
                    if isPageNumber || repeated.contains(key(line)) { continue }
                }
                kept.append(line)
            }
            let page = kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !page.isEmpty { cleanedPages.append(page) }
        }

        return cleanedPages.joined(separator: "\n\n")
    }
}

/// Fixes small-caps openings from print scans: "IT is a truth" -> "It is a truth", "MR. BENNET was" -> "Mr. Bennet was".
nonisolated enum LeadingCapsFixer {
    static func fix(paragraph: String) -> String {
        var words = paragraph.split(separator: " ", omittingEmptySubsequences: false).map(String.init)

        func isShout(_ word: String) -> Bool {
            let letters = word.filter(\.isLetter)
            return letters.count >= 2 && letters == letters.uppercased()
        }

        var runLength = 0
        while runLength < words.count, isShout(words[runLength]) { runLength += 1 }

        // Only when a normal word follows, so genuine all-caps lines (headings, shouting) stay untouched.
        guard runLength > 0, runLength < words.count, runLength <= 4,
            words[runLength].contains(where: \.isLowercase)
        else { return paragraph }

        for index in 0..<runLength {
            let word = words[index]
            words[index] = word.prefix(1).uppercased() + word.dropFirst().lowercased()
        }
        return words.joined(separator: " ")
    }
}
