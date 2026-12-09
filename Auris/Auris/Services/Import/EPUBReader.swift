import Foundation

/// Reads an EPUB into chapters using its own table of contents (EPUB3 nav or EPUB2 NCX),
/// falling back to reading order when no usable table of contents exists.
nonisolated struct EPUBReader {
    private struct ManifestItem {
        let path: String
        let mediaType: String
        let properties: Set<String>
    }

    private struct TOCEntry {
        let title: String
        let path: String
        let fragment: String?
    }

    private struct Package {
        let title: String?
        let author: String?
        let manifest: [String: ManifestItem]
        let spine: [String]
        let ncxID: String?
        let directory: String
    }

    // MARK: - Public

    func metadata(from url: URL) -> (title: String?, author: String?) {
        guard let zip = try? ZipArchive(url: url), let package = try? readPackage(zip) else {
            return (nil, nil)
        }
        return (package.title, package.author)
    }

    func read(from url: URL) throws -> ImportedBook {
        let zip = try ZipArchive(url: url)
        let package = try readPackage(zip)

        // 1. Extract text blocks for every readable spine document, remembering anchors.
        var blocks: [TextBlock] = []
        var fileStart: [String: Int] = [:]
        var anchorPosition: [String: Int] = [:]
        var spineDocuments: [(path: String, range: Range<Int>)] = []

        for idref in package.spine {
            guard let item = package.manifest[idref], Self.isDocument(item.mediaType),
                let data = try? zip.read(item.path)
            else { continue }

            let start = blocks.count
            fileStart[item.path] = start

            let extracted: (blocks: [TextBlock], trailingAnchors: [String])
            if let result = XHTMLBlockExtractor.extractWithTrailingAnchors(from: data) {
                extracted = result
            } else if let fallback = Self.fallbackBlocks(from: data) {
                extracted = (fallback, [])
            } else {
                continue
            }

            for (offset, block) in extracted.blocks.enumerated() {
                for anchor in block.anchors {
                    anchorPosition["\(item.path)#\(anchor)"] = start + offset
                }
            }
            blocks.append(contentsOf: extracted.blocks)
            for anchor in extracted.trailingAnchors {
                anchorPosition["\(item.path)#\(anchor)"] = blocks.count
            }
            spineDocuments.append((item.path, start..<blocks.count))
        }

        guard !blocks.isEmpty else { throw BookImporterError.epubTextExtractionFailed }

        // 2. Preferred path: chapters from the table of contents.
        let entries = tableOfContents(zip: zip, package: package)
        if let chapters = chapters(from: entries, bookTitle: package.title, blocks: blocks, fileStart: fileStart, anchorPosition: anchorPosition),
            !chapters.isEmpty
        {
            return ImportedBook(title: package.title, author: package.author, text: "", chapters: chapters)
        }

        // 3. Fallback: one flat text, headings on their own lines so the text splitter can find them.
        var text = ""
        for block in blocks {
            text += block.isHeading ? "\n\n\n\(block.text)\n\n" : "\(block.text)\n\n"
        }
        return ImportedBook(title: package.title, author: package.author, text: text, chapters: nil)
    }

    // MARK: - Chapters from the table of contents

    private func chapters(
        from entries: [TOCEntry],
        bookTitle: String?,
        blocks: [TextBlock],
        fileStart: [String: Int],
        anchorPosition: [String: Int]
    ) -> [ImportedChapter]? {
        struct Boundary {
            let title: String
            let position: Int
        }

        var boundaries: [Boundary] = []
        for entry in entries {
            let position: Int?
            if let fragment = entry.fragment, let anchored = anchorPosition["\(entry.path)#\(fragment)"] {
                position = anchored
            } else {
                position = fileStart[entry.path]
            }
            guard let position, position < blocks.count else { continue }

            // Several entries at one position (e.g. a part and its first chapter): keep the deepest.
            if let last = boundaries.last, last.position == position {
                boundaries[boundaries.count - 1] = Boundary(title: entry.title, position: position)
            } else if let last = boundaries.last, position < last.position {
                continue
            } else {
                boundaries.append(Boundary(title: entry.title, position: position))
            }
        }

        guard boundaries.count >= 2 else { return nil }

        struct Candidate {
            let title: String
            let text: String
            let wordCount: Int
        }

        var candidates: [Candidate] = []
        for (index, boundary) in boundaries.enumerated() {
            let end = index + 1 < boundaries.count ? boundaries[index + 1].position : blocks.count
            var range = Array(blocks[boundary.position..<end])

            // The heading is used for the title (it can carry the real "CHAPTER II." label).
            var headingText = ""
            if let first = range.first, first.isHeading {
                headingText = first.text
                range.removeFirst()
            }

            let title = Self.bestTitle(tocLabel: boundary.title, heading: headingText)
            let text = range.map { LeadingCapsFixer.fix(paragraph: $0.text) }.joined(separator: "\n\n")
            let words = text.split(whereSeparator: \.isWhitespace).count
            candidates.append(Candidate(title: title, text: text, wordCount: words))
        }

        // Drop front/back matter by title, and short non-chapter entries before the first real chapter.
        let hasChapterLike = candidates.contains { ChapterTitle.isChapterLike($0.title) }
        var seenChapter = false
        var result: [ImportedChapter] = []

        for candidate in candidates {
            if ChapterTitle.isFrontOrBackMatter(candidate.title) { continue }

            let chapterLike = ChapterTitle.isChapterLike(candidate.title)
            if chapterLike { seenChapter = true }
            if hasChapterLike, !seenChapter, candidate.wordCount < 300 || Self.isBookTitle(candidate.title, bookTitle) { continue }
            if candidate.wordCount < 3 { continue }

            result.append(ImportedChapter(title: candidate.title, text: candidate.text))
        }

        return result
    }

    private static func isBookTitle(_ title: String, _ bookTitle: String?) -> Bool {
        guard let bookTitle else { return false }
        func simplify(_ value: String) -> String {
            value.lowercased().filter { $0.isLetter || $0.isNumber }
        }
        let lhs = simplify(title)
        let rhs = simplify(bookTitle)
        return !lhs.isEmpty && !rhs.isEmpty && (lhs == rhs || lhs.contains(rhs) || rhs.contains(lhs))
    }

    private static func bestTitle(tocLabel: String, heading: String) -> String {
        let fromHeading = ChapterTitle.normalize(heading)
        let fromLabel = ChapterTitle.normalize(tocLabel)

        // A heading that carries an explicit "Chapter N" label is the most reliable source.
        if ChapterTitle.isChapterLike(fromHeading), fromHeading.hasPrefix("Chapter") || fromHeading.hasPrefix("Part") || fromHeading.hasPrefix("Book") {
            return fromHeading
        }
        if !fromLabel.isEmpty { return fromLabel }
        return fromHeading
    }

    // MARK: - Table of contents

    private func tableOfContents(zip: ZipArchive, package: Package) -> [TOCEntry] {
        var entries: [TOCEntry] = []

        if let nav = package.manifest.values.first(where: { $0.properties.contains("nav") }),
            let data = try? zip.read(nav.path), let root = XMLTree.parse(data)
        {
            entries = Self.navEntries(root: root, directory: Self.directory(of: nav.path))
        }

        if entries.count < 2 {
            let ncxItem = package.ncxID.flatMap { package.manifest[$0] }
                ?? package.manifest.values.first { $0.mediaType == "application/x-dtbncx+xml" }
            if let ncxItem, let data = try? zip.read(ncxItem.path), let root = XMLTree.parse(data) {
                let ncxEntries = Self.ncxEntries(root: root, directory: Self.directory(of: ncxItem.path))
                if ncxEntries.count > entries.count { entries = ncxEntries }
            }
        }

        return entries
    }

    private static func navEntries(root: XMLNode, directory: String) -> [TOCEntry] {
        let navs = root.descendants(named: "nav")
        let toc = navs.first { ($0.attribute("epub:type") ?? "").contains("toc") } ?? navs.first
        guard let toc else { return [] }

        return toc.descendants(named: "a").compactMap { anchor in
            guard let href = anchor.attribute("href"), let target = resolve(href, in: directory) else { return nil }
            let title = anchor.fullText.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return TOCEntry(title: title, path: target.path, fragment: target.fragment)
        }
    }

    private static func ncxEntries(root: XMLNode, directory: String) -> [TOCEntry] {
        var entries: [TOCEntry] = []

        func walk(_ node: XMLNode) {
            for child in node.children where child.name == "navpoint" {
                if let src = child.firstChild(named: "content")?.attribute("src"),
                    let target = resolve(src, in: directory)
                {
                    let title = (child.firstChild(named: "navlabel")?.fullText ?? "")
                        .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    entries.append(TOCEntry(title: title, path: target.path, fragment: target.fragment))
                }
                walk(child)
            }
        }

        if let navMap = root.descendants(named: "navmap").first { walk(navMap) }
        return entries
    }

    // MARK: - Package

    private func readPackage(_ zip: ZipArchive) throws -> Package {
        let container = try zip.read("META-INF/container.xml")
        guard let containerRoot = XMLTree.parse(container),
            let opfPath = containerRoot.descendants(named: "rootfile").first?.attribute("full-path")
        else { throw BookImporterError.epubMissingOPF }

        let opfData = try zip.read(opfPath)
        guard let opf = XMLTree.parse(opfData) else { throw BookImporterError.epubMissingOPF }

        let directory = Self.directory(of: opfPath)

        let metadata = opf.firstChild(named: "metadata")
        let title = Self.cleaned(metadata?.descendants(named: "title").first?.fullText)
        let author = Self.cleaned(metadata?.descendants(named: "creator").first?.fullText)

        var manifest: [String: ManifestItem] = [:]
        for item in opf.firstChild(named: "manifest")?.children ?? [] where item.name == "item" {
            guard let id = item.attribute("id"), let href = item.attribute("href"),
                let target = Self.resolve(href, in: directory)
            else { continue }
            manifest[id] = ManifestItem(
                path: target.path,
                mediaType: (item.attribute("media-type") ?? "").lowercased(),
                properties: Set((item.attribute("properties") ?? "").split(separator: " ").map(String.init))
            )
        }

        let spineNode = opf.firstChild(named: "spine")
        let spine = (spineNode?.children ?? []).compactMap { $0.name == "itemref" ? $0.attribute("idref") : nil }
        guard !spine.isEmpty else { throw BookImporterError.epubMissingOPF }

        return Package(
            title: title,
            author: author,
            manifest: manifest,
            spine: spine,
            ncxID: spineNode?.attribute("toc"),
            directory: directory
        )
    }

    // MARK: - Helpers

    private static func isDocument(_ mediaType: String) -> Bool {
        mediaType == "application/xhtml+xml" || mediaType == "text/html"
    }

    private static func cleaned(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func directory(of path: String) -> String {
        guard let slash = path.lastIndex(of: "/") else { return "" }
        return String(path[..<slash])
    }

    /// Resolves an href relative to `directory` into a normalized archive path plus optional fragment.
    private static func resolve(_ href: String, in directory: String) -> (path: String, fragment: String?)? {
        let decoded = href.removingPercentEncoding ?? href
        let parts = decoded.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        guard let rawPath = parts.first, !rawPath.isEmpty else { return nil }
        let fragment = parts.count > 1 ? String(parts[1]) : nil

        var components = directory.isEmpty ? [] : directory.split(separator: "/").map(String.init)
        for component in rawPath.split(separator: "/") {
            switch component {
            case ".": continue
            case "..": _ = components.popLast()
            default: components.append(String(component))
            }
        }
        return (components.joined(separator: "/"), fragment)
    }

    /// Regex-based extraction for documents that are not well-formed XML.
    private static func fallbackBlocks(from data: Data) -> [TextBlock]? {
        guard var text = XMLTree.decode(data) else { return nil }

        let bodyPattern = #"(?is)<body[^>]*>(.*?)</body>"#
        if let regex = try? NSRegularExpression(pattern: bodyPattern),
            let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
            let range = Range(match.range(at: 1), in: text)
        {
            text = String(text[range])
        }

        text = text.replacingOccurrences(of: #"(?is)<(script|style)[^>]*>.*?</\1>"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?is)</(p|div|h[1-6]|li|blockquote|tr)>|<br\s*/?>"#, with: "\n\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?is)<[^>]+>"#, with: " ", options: .regularExpression)
        text = HTMLEntities.replaceNamedEntities(in: text)

        let blocks = text.components(separatedBy: "\n\n").compactMap { chunk -> TextBlock? in
            let cleaned = chunk.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? nil : TextBlock(text: cleaned, isHeading: false, anchors: [])
        }
        return blocks.isEmpty ? nil : blocks
    }
}
