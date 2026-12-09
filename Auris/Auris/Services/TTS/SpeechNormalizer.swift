import Foundation

/// Rewrites book text into what a narrator would actually say: user pronunciations, abbreviations,
/// numbers, currency, years and typographic symbols. Runs before sentence splitting so that
/// "Mr. Darcy" is no longer mistaken for the end of a sentence.
nonisolated struct SpeechNormalizer {
    /// Whole-word replacements applied first, case-insensitively (e.g. "Hermione" → "Her my oh nee").
    var pronunciations: [String: String] = [:]

    func normalize(_ text: String) -> String {
        var result = text
        result = applyPronunciations(to: result)
        result = expandAbbreviations(in: result)
        result = replaceSymbols(in: result)
        result = expandNumbers(in: result)
        return result
    }

    // MARK: - Pronunciations

    private func applyPronunciations(to text: String) -> String {
        var result = text
        // Longest keys first so "New York City" wins over "New York".
        for key in pronunciations.keys.sorted(by: { $0.count > $1.count }) {
            let trimmed = key.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, let value = pronunciations[key] else { continue }
            let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: trimmed) + "(?![\\p{L}\\p{N}])"
            result = result.replacingOccurrences(
                of: pattern,
                with: NSRegularExpression.escapedTemplate(for: value),
                options: [.regularExpression, .caseInsensitive]
            )
        }
        return result
    }

    // MARK: - Abbreviations

    private static let titles: [(String, String)] = [
        ("Mr", "Mister"), ("Mrs", "Missus"), ("Ms", "Miss"), ("Dr", "Doctor"), ("Prof", "Professor"),
        ("St", "Saint"), ("Capt", "Captain"), ("Col", "Colonel"), ("Gen", "General"), ("Lt", "Lieutenant"),
        ("Sgt", "Sergeant"), ("Rev", "Reverend"), ("Hon", "Honourable"), ("Gov", "Governor"),
        ("Messrs", "Messieurs"), ("Mme", "Madame"), ("Mlle", "Mademoiselle"), ("Jr", "Junior"), ("Sr", "Senior"),
    ]

    private static let general: [(String, String)] = [
        (#"\be\.g\."#, "for example"), (#"\bi\.e\."#, "that is"), (#"\betc\.(?=\s+[\p{Lu}])"#, "et cetera."), (#"\betc\."#, "et cetera"),
        (#"\bvs?\.(?=\s)"#, "versus"), (#"\bviz\."#, "namely"), (#"\bcf\."#, "compare"),
        (#"\bNo\.(?=\s*\d)"#, "Number"), (#"\bno\.(?=\s*\d)"#, "number"),
    ]

    private func expandAbbreviations(in text: String) -> String {
        var result = text
        for (abbr, full) in Self.titles {
            // Only when followed by a capitalised word or end: keeps "Dr." in "Dr. Smith" but is safe elsewhere.
            result = result.replacingOccurrences(
                of: "\\b\(abbr)\\.(?=\\s+[\\p{Lu}])",
                with: full,
                options: .regularExpression
            )
        }
        for (pattern, replacement) in Self.general {
            result = result.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return result
    }

    // MARK: - Symbols

    private func replaceSymbols(in text: String) -> String {
        var result = text
        let pairs: [(String, String)] = [
            ("&", " and "), ("…", "... "), ("—", ", "), ("–", ", "), ("\u{00A0}", " "),
            ("\u{2018}", "'"), ("\u{2019}", "'"), ("\u{201C}", "\""), ("\u{201D}", "\""),
            ("*", ""), ("_", ""), ("§", "section "), ("°", " degrees"),
        ]
        for (symbol, replacement) in pairs {
            result = result.replacingOccurrences(of: symbol, with: replacement)
        }
        result = result.replacingOccurrences(of: #" {2,}"#, with: " ", options: .regularExpression)
        result = result.replacingOccurrences(of: #" ,"#, with: ",", options: .regularExpression)
        return result
    }

    // MARK: - Numbers

    private static let speller: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        formatter.locale = Locale(identifier: "en_US")
        return formatter
    }()

    private func spell(_ value: Int) -> String {
        Self.speller.string(from: NSNumber(value: value))?.replacingOccurrences(of: "-", with: " ") ?? String(value)
    }

    private func spellYear(_ year: Int) -> String {
        if year >= 2000, year <= 2009 { return spell(year) }
        let high = year / 100, low = year % 100
        if low == 0 { return "\(spell(high)) hundred" }
        if low < 10 { return "\(spell(high)) oh \(spell(low))" }
        return "\(spell(high)) \(spell(low))"
    }

    private static let ordinalWords: [String: String] = [
        "one": "first", "two": "second", "three": "third", "five": "fifth", "eight": "eighth",
        "nine": "ninth", "twelve": "twelfth", "zero": "zeroth",
    ]

    /// "twenty one" → "twenty first"; "forty" → "fortieth"; "four" → "fourth".
    private func ordinal(_ value: Int) -> String {
        var words = spell(value).split(separator: " ").map(String.init)
        guard let last = words.popLast() else { return String(value) }
        let converted: String
        if let special = Self.ordinalWords[last] {
            converted = special
        } else if last.hasSuffix("y") {
            converted = last.dropLast() + "ieth"
        } else {
            converted = last + "th"
        }
        return (words + [converted]).joined(separator: " ")
    }

    private func expandNumbers(in text: String) -> String {
        var result = text

        // Currency: $5, $1,200.50, £3, €10
        result = replace(in: result, pattern: #"([$£€])(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{2}))?"#) { match in
            let unit = ["$": ("dollar", "cent"), "£": ("pound", "penny"), "€": ("euro", "cent")][match[1]] ?? ("dollar", "cent")
            guard let whole = Int(match[2].replacingOccurrences(of: ",", with: "")) else { return match[0] }
            var out = "\(spell(whole)) \(unit.0)\(whole == 1 ? "" : "s")"
            if match.count > 3, let cents = Int(match[3]), cents > 0 {
                out += " and \(spell(cents)) \(unit.1 == "penny" ? (cents == 1 ? "penny" : "pence") : unit.1 + (cents == 1 ? "" : "s"))"
            }
            return out
        }

        // Percentages
        result = replace(in: result, pattern: #"(\d+(?:\.\d+)?)\s?%"#) { match in
            "\(self.decimal(match[1])) percent"
        }

        // Ordinals: 1st, 2nd, 3rd, 4th
        result = replace(in: result, pattern: #"\b(\d+)(?:st|nd|rd|th)\b"#) { match in
            Int(match[1]).map(self.ordinal) ?? match[0]
        }

        // Times: 3:30
        result = replace(in: result, pattern: #"\b(\d{1,2}):(\d{2})\b"#) { match in
            guard let h = Int(match[1]), let m = Int(match[2]), h <= 24, m < 60 else { return match[0] }
            if m == 0 { return "\(self.spell(h)) o'clock" }
            return m < 10 ? "\(self.spell(h)) oh \(self.spell(m))" : "\(self.spell(h)) \(self.spell(m))"
        }

        // Years (4 digits, 1100–2099) not followed by more number grouping
        result = replace(in: result, pattern: #"(?<![\d,.])(1[1-9]\d{2}|20\d{2})(?![\d,])(?!\.\d)"#) { match in
            Int(match[1]).map(self.spellYear) ?? match[0]
        }

        // Grouped / plain numbers and decimals
        result = replace(in: result, pattern: #"(?<![\d.])(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d+))?(?!\d)"#) { match in
            guard let whole = Int(match[1].replacingOccurrences(of: ",", with: "")) else { return match[0] }
            var out = self.spell(whole)
            if match.count > 2, !match[2].isEmpty {
                out += " point " + match[2].map { self.spell(Int(String($0)) ?? 0) }.joined(separator: " ")
            }
            return out
        }

        return result
    }

    private func decimal(_ text: String) -> String {
        let parts = text.split(separator: ".", maxSplits: 1).map(String.init)
        guard let whole = Int(parts[0]) else { return text }
        var out = spell(whole)
        if parts.count == 2 {
            out += " point " + parts[1].map { spell(Int(String($0)) ?? 0) }.joined(separator: " ")
        }
        return out
    }

    /// Regex replace with a closure receiving capture groups (index 0 is the whole match; unmatched groups are "").
    private func replace(in text: String, pattern: String, transform: ([String]) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        var output = ""
        var cursor = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let groups = (0..<match.numberOfRanges).map { index -> String in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
            output += transform(groups)
            cursor = match.range.location + match.range.length
        }
        output += ns.substring(from: cursor)
        return output
    }
}
