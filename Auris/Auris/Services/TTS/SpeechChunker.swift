import Foundation

/// A piece of text small enough for one synthesis pass, plus the silence to append after it.
nonisolated struct SpeechChunk: Equatable {
    let text: String
    let pauseAfter: TimeInterval
}

/// Splits chapter text into sentence-grouped chunks for the TTS model.
///
/// Kokoro accepts at most ~510 phoneme tokens per pass, so long chapters must be split.
/// Chunks never cross paragraph boundaries so paragraph breaks can get a longer pause.
nonisolated struct SpeechChunker {
    var maxCharacters = 350
    var sentencePause: TimeInterval = 0.25
    var paragraphPause: TimeInterval = 0.7

    func chunks(from text: String) -> [SpeechChunk] {
        var result: [SpeechChunk] = []

        for paragraph in paragraphs(in: text) {
            var paragraphChunks: [String] = []
            var current = ""

            for sentence in sentences(in: paragraph) {
                for piece in split(sentence) {
                    if !current.isEmpty, current.count + piece.count + 1 > maxCharacters {
                        paragraphChunks.append(current)
                        current = ""
                    }
                    current += (current.isEmpty ? "" : " ") + piece
                }
            }
            if !current.isEmpty {
                paragraphChunks.append(current)
            }

            for (index, chunk) in paragraphChunks.enumerated() {
                let isLast = index == paragraphChunks.count - 1
                result.append(SpeechChunk(text: chunk, pauseAfter: isLast ? paragraphPause : sentencePause))
            }
        }

        return result
    }

    // MARK: - Private

    private func paragraphs(in text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        return normalized
            .components(separatedBy: "\n\n")
            .map(clean)
            .filter(hasSpeakableContent)
    }

    /// Collapses hard-wrapped lines and repeated whitespace, and rejoins hyphenated line breaks.
    private func clean(_ paragraph: String) -> String {
        var text = paragraph.replacingOccurrences(of: "-\n", with: "")
        text = text.replacingOccurrences(of: "\n", with: " ")
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func sentences(in paragraph: String) -> [String] {
        var sentences: [String] = []
        paragraph.enumerateSubstrings(in: paragraph.startIndex..., options: .bySentences) { substring, _, _, _ in
            guard let trimmed = substring?.trimmingCharacters(in: .whitespacesAndNewlines),
                hasSpeakableContent(trimmed)
            else { return }
            sentences.append(trimmed)
        }
        return sentences
    }

    /// Breaks a single over-long sentence at commas/semicolons, then at spaces.
    private func split(_ sentence: String) -> [String] {
        guard sentence.count > maxCharacters else { return [sentence] }

        var pieces: [String] = []
        var current = ""

        for word in sentence.split(separator: " ", omittingEmptySubsequences: true) {
            let candidate = current.isEmpty ? String(word) : current + " " + word
            if candidate.count > maxCharacters, !current.isEmpty {
                pieces.append(current)
                current = String(word)
            } else {
                current = candidate
            }

            if let last = current.last, ",;:".contains(last), current.count > maxCharacters / 2 {
                pieces.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            pieces.append(current)
        }
        return pieces
    }

    private func hasSpeakableContent(_ text: String) -> Bool {
        text.contains { $0.isLetter || $0.isNumber }
    }
}
