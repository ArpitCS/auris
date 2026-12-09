import Foundation

nonisolated struct ChapterSplitter {
    func splitIntoChapters(text: String, title: String) -> [Chapter] {
        let normalized = normalize(text)

        let structural = splitUsingStructuralMarkers(normalized)
        if structural.count >= 2 {
            return makeChapters(from: trimmingEnding(structural))
        }

        let heuristic = splitUsingBlankLineTitleHeuristic(normalized)
        if heuristic.count >= 2 {
            return makeChapters(from: trimmingEnding(heuristic))
        }

        let fallback = splitUsingFixedLength(normalized, targetWordsPerChunk: 3000)
        return makeChapters(from: trimmingEnding(fallback))
    }

    /// Builds chapters from pre-divided content (e.g. an EPUB's table of contents).
    func chapters(from imported: [ImportedChapter]) -> [Chapter] {
        makeChapters(from: trimmingEnding(imported.map { ChapterChunk(title: $0.title, rawText: $0.text) }))
    }

    func estimatedDuration(for text: String, wordsPerMinute: Int = 150) -> Double {
        let safeWPM = max(wordsPerMinute, 1)
        let words = wordCount(in: text)
        return (Double(words) / Double(safeWPM)) * 60.0
    }

    private func splitUsingStructuralMarkers(_ text: String) -> [ChapterChunk] {
        let headings = findStructuralHeadings(in: text)
        guard !headings.isEmpty else { return [] }

        var chunks: [ChapterChunk] = []
        for index in headings.indices {
            let current = headings[index]
            let nextStart = index + 1 < headings.count ? headings[index + 1].start : text.endIndex
            let body = text[current.bodyStart..<nextStart].trimmingCharacters(in: .whitespacesAndNewlines)

            guard !body.isEmpty else { continue }
            chunks.append(ChapterChunk(title: cleanTitle(current.title), rawText: body))
        }

        return chunks
    }

    private func splitUsingBlankLineTitleHeuristic(_ text: String) -> [ChapterChunk] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard !lines.isEmpty else { return [] }

        var lineStarts: [String.Index] = []
        var cursor = text.startIndex
        for line in lines {
            lineStarts.append(cursor)
            cursor = text.index(cursor, offsetBy: line.count, limitedBy: text.endIndex) ?? text.endIndex
            if cursor < text.endIndex {
                cursor = text.index(after: cursor)
            }
        }

        var headingLineIndexes: [Int] = []
        var blankRun = 0

        for index in lines.indices {
            let trimmed = lines[index].trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                blankRun += 1
                continue
            }

            if blankRun >= 2, isLikelyChapterTitleLine(trimmed) {
                headingLineIndexes.append(index)
            }

            blankRun = 0
        }

        guard !headingLineIndexes.isEmpty else { return [] }

        var chunks: [ChapterChunk] = []
        for (position, lineIndex) in headingLineIndexes.enumerated() {
            let title = cleanTitle(lines[lineIndex])
            let bodyStartLine = min(lineIndex + 1, lines.count - 1)
            let bodyStart = lineStarts[bodyStartLine]

            let nextStart: String.Index
            if position + 1 < headingLineIndexes.count {
                nextStart = lineStarts[headingLineIndexes[position + 1]]
            } else {
                nextStart = text.endIndex
            }

            let body = text[bodyStart..<nextStart].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { continue }
            chunks.append(ChapterChunk(title: title, rawText: body))
        }

        return chunks
    }

    private func splitUsingFixedLength(_ text: String, targetWordsPerChunk: Int) -> [ChapterChunk] {
        let wordRanges = wordRanges(in: text)
        guard !wordRanges.isEmpty else {
            return [ChapterChunk(title: "Chapter 1", rawText: "")]
        }

        if wordRanges.count <= targetWordsPerChunk {
            return [ChapterChunk(title: "Chapter 1", rawText: text.trimmingCharacters(in: .whitespacesAndNewlines))]
        }

        var breakpoints: [String.Index] = []
        var target = targetWordsPerChunk
        while target < wordRanges.count {
            let approximate = wordRanges[target].lowerBound
            if let boundary = nearestSentenceBoundary(in: text, around: approximate),
                boundary > (breakpoints.last ?? text.startIndex),
                boundary < text.endIndex
            {
                breakpoints.append(boundary)
            }
            target += targetWordsPerChunk
        }

        if breakpoints.isEmpty {
            return [ChapterChunk(title: "Chapter 1", rawText: text.trimmingCharacters(in: .whitespacesAndNewlines))]
        }

        var chunks: [ChapterChunk] = []
        var segmentStart = text.startIndex

        for boundary in breakpoints {
            let content = text[segmentStart..<boundary].trimmingCharacters(in: .whitespacesAndNewlines)
            if !content.isEmpty {
                chunks.append(ChapterChunk(title: "Chapter \(chunks.count + 1)", rawText: content))
            }
            segmentStart = boundary
        }

        let tail = text[segmentStart..<text.endIndex].trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty {
            chunks.append(ChapterChunk(title: "Chapter \(chunks.count + 1)", rawText: tail))
        }

        return chunks
    }

    /// Cuts end-of-book material (after "THE END", or trailing ALL-CAPS imprint lines) from the last chapter.
    private func trimmingEnding(_ chunks: [ChapterChunk]) -> [ChapterChunk] {
        guard let last = chunks.last else { return chunks }

        var paragraphs = last.rawText.components(separatedBy: "\n\n")

        if let endIndex = paragraphs.lastIndex(where: { paragraph in
            let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: ".*- "))
            return trimmed.caseInsensitiveCompare("the end") == .orderedSame || trimmed.caseInsensitiveCompare("finis") == .orderedSame
        }), endIndex >= paragraphs.count - 6 {
            paragraphs.removeSubrange(endIndex...)
        }

        while let tail = paragraphs.last {
            let letters = tail.filter(\.isLetter)
            let isShout = !letters.isEmpty && letters == letters.uppercased() && letters.count < 160
            if tail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isShout {
                paragraphs.removeLast()
            } else {
                break
            }
        }

        var result = chunks
        result[result.count - 1] = ChapterChunk(
            title: last.title,
            rawText: paragraphs.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        )
        return result
    }

    private func makeChapters(from chunks: [ChapterChunk]) -> [Chapter] {
        let placeholderAudiobookID = UUID()

        return chunks.enumerated().map { offset, chunk in
            Chapter(
                id: UUID(),
                audiobookID: placeholderAudiobookID,
                index: offset,
                title: chunk.title.isEmpty ? "Chapter \(offset + 1)" : chunk.title,
                rawText: chunk.rawText,
                audioFileURL: nil,
                durationSeconds: nil,
                generationStatus: .pending,
                generatedAt: nil
            )
        }
    }

    private func findStructuralHeadings(in text: String) -> [HeadingBoundary] {
        let pattern = #"(?im)^(\s*(?:chapter|part|book)\s+(?:\d+|[ivxlcdm]+)\b[^\n]*|\s*(?:prologue|epilogue|afterword)\b[^\n]*|\s*[IVXLCDM]{1,10}\s*)$"#

        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return []
        }

        let nsText = text as NSString
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: nsText.length))

        return matches.compactMap { match in
            guard
                let titleRange = Range(match.range(at: 1), in: text),
                let fullRange = Range(match.range(at: 0), in: text)
            else {
                return nil
            }

            let lineText = String(text[titleRange])
            var bodyStart = fullRange.upperBound
            while bodyStart < text.endIndex,
                text[bodyStart] == "\n" || text[bodyStart] == "\r"
            {
                bodyStart = text.index(after: bodyStart)
            }

            return HeadingBoundary(start: fullRange.lowerBound, bodyStart: bodyStart, title: lineText)
        }
    }

    private func nearestSentenceBoundary(in text: String, around index: String.Index) -> String.Index? {
        let maxDistance = 1200
        let lower = text.index(index, offsetBy: -maxDistance, limitedBy: text.startIndex) ?? text.startIndex
        let upper = text.index(index, offsetBy: maxDistance, limitedBy: text.endIndex) ?? text.endIndex

        var bestForward: String.Index?
        var cursor = index
        while cursor < upper {
            let character = text[cursor]
            if character == "." || character == "!" || character == "?" {
                let next = text.index(after: cursor)
                if next == text.endIndex || text[next].isWhitespace || text[next] == "\n" {
                    bestForward = next
                    break
                }
            }
            cursor = text.index(after: cursor)
        }

        var bestBackward: String.Index?
        if index > lower {
            cursor = text.index(before: index)
            while true {
                let character = text[cursor]
                if character == "." || character == "!" || character == "?" {
                    let next = text.index(after: cursor)
                    if next == text.endIndex || text[next].isWhitespace || text[next] == "\n" {
                        bestBackward = next
                        break
                    }
                }

                if cursor == lower { break }
                cursor = text.index(before: cursor)
            }
        }

        switch (bestBackward, bestForward) {
        case (.some(let back), .some(let forward)):
            let backDistance = text.distance(from: back, to: index)
            let forwardDistance = text.distance(from: index, to: forward)
            return abs(backDistance) <= abs(forwardDistance) ? back : forward
        case (.some(let back), .none):
            return back
        case (.none, .some(let forward)):
            return forward
        case (.none, .none):
            return nearestWhitespace(in: text, around: index)
        }
    }

    private func nearestWhitespace(in text: String, around index: String.Index) -> String.Index? {
        var forward = index
        while forward < text.endIndex {
            if text[forward].isWhitespace { return forward }
            forward = text.index(after: forward)
        }

        if index > text.startIndex {
            var backward = text.index(before: index)
            while true {
                if text[backward].isWhitespace { return backward }
                if backward == text.startIndex { break }
                backward = text.index(before: backward)
            }
        }

        return nil
    }

    private func isLikelyChapterTitleLine(_ line: String) -> Bool {
        guard !line.isEmpty, line.count <= 60 else { return false }

        if isAllCaps(line) {
            return true
        }

        return isTitleCase(line)
    }

    private func isAllCaps(_ text: String) -> Bool {
        let letters = text.filter { $0.isLetter }
        guard !letters.isEmpty else { return false }
        return letters == letters.uppercased()
    }

    private func isTitleCase(_ text: String) -> Bool {
        let words = text.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return false }

        let uppercaseStarts = words.filter { word in
            guard let first = word.first else { return false }
            return first.isLetter && first.isUppercase
        }.count

        return Double(uppercaseStarts) / Double(words.count) >= 0.7
    }

    private func cleanTitle(_ raw: String) -> String {
        ChapterTitle.normalize(raw)
    }

    private func normalize(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private func wordRanges(in text: String) -> [Range<String.Index>] {
        let pattern = #"\S+"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return []
        }

        let nsText = text as NSString
        return regex.matches(in: text, options: [], range: NSRange(location: 0, length: nsText.length))
            .compactMap { Range($0.range, in: text) }
    }

    private func wordCount(in text: String) -> Int {
        wordRanges(in: text).count
    }
}

nonisolated private struct ChapterChunk {
    let title: String
    let rawText: String
}

nonisolated private struct HeadingBoundary {
    let start: String.Index
    let bodyStart: String.Index
    let title: String
}
