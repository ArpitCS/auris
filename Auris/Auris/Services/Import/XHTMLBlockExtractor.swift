import Foundation

/// A paragraph or heading of readable text, plus the element ids (anchors) that point at it.
nonisolated struct TextBlock {
    var text: String
    var isHeading: Bool
    var anchors: [String]
}

/// Extracts readable text blocks from an XHTML document, skipping scripts, figures, page numbers,
/// note references and Project Gutenberg boilerplate.
nonisolated final class XHTMLBlockExtractor: NSObject, XMLParserDelegate {
    private struct Frame {
        let name: String
        let skips: Bool
        let isBlock: Bool
        let isHeading: Bool
    }

    private static let blockElements: Set<String> = [
        "p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "li", "ul", "ol", "blockquote", "section",
        "article", "tr", "table", "pre", "dd", "dt", "dl", "body", "aside", "header", "footer", "hr",
        "figcaption", "caption",
    ]
    private static let headingElements: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]
    private static let skippedElements: Set<String> = ["head", "script", "style", "figure", "svg", "nav", "img", "math"]
    private static let skippedClassFragments = [
        "pg-boilerplate", "pgheader", "pgfooter", "pagenum", "pageno", "pagebreak", "noteref", "footnote-ref",
        "figcenter", "caption",
    ]
    private static let editorialNote = try? NSRegularExpression(
        pattern: #"(?i)^\[\s*(illustration|copyright|frontispiece|transcriber|decoration)"#
    )

    private var frames: [Frame] = []
    private var skipDepth = 0
    private var headingDepth = 0
    private var buffer = ""
    private var pendingAnchors: [String] = []
    private(set) var blocks: [TextBlock] = []

    /// Parses `data`; returns `nil` if the document is not well-formed XML. `trailingAnchors` are ids
    /// declared after the last block; they belong to whatever content follows.
    static func extractWithTrailingAnchors(from data: Data) -> (blocks: [TextBlock], trailingAnchors: [String])? {
        guard let string = XMLTree.decode(data) else { return nil }
        let prepared = HTMLEntities.replaceNamedEntities(in: string)
        guard let preparedData = prepared.data(using: .utf8) else { return nil }

        let extractor = XHTMLBlockExtractor()
        let parser = XMLParser(data: preparedData)
        parser.delegate = extractor
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else { return nil }

        extractor.flush()
        return (extractor.blocks, extractor.pendingAnchors)
    }

    // MARK: - XMLParserDelegate

    func parser(
        _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
        qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
    ) {
        let name = XMLTree.localName(elementName)

        if let id = attributeDict["id"], !id.isEmpty {
            pendingAnchors.append(id)
        }

        let skips = Self.shouldSkip(name: name, attributes: attributeDict)
        let isBlock = Self.blockElements.contains(name)
        let isHeading = Self.headingElements.contains(name)

        if isBlock && skipDepth == 0 { flush() }
        if skips { skipDepth += 1 }
        if isHeading && skipDepth == 0 { headingDepth += 1 }
        if name == "br" && skipDepth == 0 { buffer += " " }

        frames.append(Frame(name: name, skips: skips, isBlock: isBlock, isHeading: isHeading))
    }

    func parser(
        _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        guard let frame = frames.popLast() else { return }

        if frame.isBlock && skipDepth == 0 { flush() }
        if frame.isHeading && skipDepth == 0 { headingDepth = max(0, headingDepth - 1) }
        if frame.skips { skipDepth = max(0, skipDepth - 1) }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard skipDepth == 0 else { return }
        buffer += string
    }

    // MARK: - Private

    private static func shouldSkip(name: String, attributes: [String: String]) -> Bool {
        if skippedElements.contains(name) { return true }

        if let epubType = attributes["epub:type"]?.lowercased(),
            epubType.contains("pagebreak") || epubType.contains("noteref")
        {
            return true
        }
        if let role = attributes["role"]?.lowercased(), role.contains("doc-pagebreak") || role.contains("doc-noteref") {
            return true
        }

        let classes = (attributes["class"] ?? "").lowercased()
        return skippedClassFragments.contains { classes.contains($0) }
    }

    private func flush() {
        let text = buffer
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        buffer = ""

        guard !text.isEmpty else { return }

        if let regex = Self.editorialNote,
            regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
        {
            return
        }

        blocks.append(TextBlock(text: text, isHeading: headingDepth > 0, anchors: pendingAnchors))
        pendingAnchors = []
    }
}
