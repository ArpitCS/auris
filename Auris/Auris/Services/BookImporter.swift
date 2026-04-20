import Foundation
import PDFKit

struct BookImporter {
    func importText(from url: URL) throws -> String {
        switch url.pathExtension.lowercased() {
        case "txt":
            return try importTXT(from: url)
        case "epub":
            return try importEPUB(from: url)
        case "pdf":
            return try importPDF(from: url)
        default:
            throw BookImporterError.unsupportedFileType(url.pathExtension)
        }
    }

    private func importTXT(from url: URL) throws -> String {
        let data = try Data(contentsOf: url)

        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }

        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            let stripped = data.dropFirst(3)
            if let bomUTF8 = String(data: stripped, encoding: .utf8) {
                return bomUTF8
            }
        }

        throw BookImporterError.txtDecodingFailed
    }

    private func importEPUB(from url: URL) throws -> String {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AurisEPUB-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)

        defer {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }

        try unzipEPUB(at: url, to: temporaryDirectory)

        let containerURL = temporaryDirectory
            .appendingPathComponent("META-INF", isDirectory: true)
            .appendingPathComponent("container.xml", isDirectory: false)
        let containerXML = try String(contentsOf: containerURL, encoding: .utf8)

        guard let opfRelativePath = extractRootOPFPath(fromContainerXML: containerXML) else {
            throw BookImporterError.epubMissingOPF
        }

        let opfURL = temporaryDirectory.appendingPathComponent(opfRelativePath, isDirectory: false)
        let opfXML = try String(contentsOf: opfURL, encoding: .utf8)

        let manifest = parseManifest(fromOPFXML: opfXML)
        let spine = parseSpine(fromOPFXML: opfXML)
        let opfDirectory = opfURL.deletingLastPathComponent()

        let contentFiles = spine.compactMap { idref -> URL? in
            guard let href = manifest[idref] else { return nil }
            return opfDirectory.appendingPathComponent(href, isDirectory: false)
        }

        let textChunks = try contentFiles.map { fileURL in
            let markup = try String(contentsOf: fileURL, encoding: .utf8)
            return extractReadableText(fromMarkup: markup)
        }.filter { !$0.isEmpty }

        guard !textChunks.isEmpty else {
            throw BookImporterError.epubTextExtractionFailed
        }

        return textChunks.joined(separator: "\n\n")
    }

    private func importPDF(from url: URL) throws -> String {
        guard let document = PDFDocument(url: url) else {
            throw BookImporterError.pdfOpenFailed
        }

        var pages: [String] = []
        pages.reserveCapacity(document.pageCount)

        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            let pageText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !pageText.isEmpty {
                pages.append(pageText)
            }
        }

        guard !pages.isEmpty else {
            throw BookImporterError.pdfTextExtractionFailed
        }

        return pages.joined(separator: "\n\n")
    }

    private func unzipEPUB(at epubURL: URL, to destinationDirectory: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-qq", "-o", epubURL.path, "-d", destinationDirectory.path]

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            throw BookImporterError.epubUnzipFailed(error.localizedDescription)
        }

        guard process.terminationStatus == 0 else {
            throw BookImporterError.epubUnzipFailed("unzip exited with code \(process.terminationStatus)")
        }
    }

    private func extractRootOPFPath(fromContainerXML xml: String) -> String? {
        let pattern = #"<rootfile[^>]*full-path=["']([^"']+)["'][^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }

        let ns = xml as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard
            let match = regex.firstMatch(in: xml, options: [], range: range),
            let resultRange = Range(match.range(at: 1), in: xml)
        else {
            return nil
        }

        return String(xml[resultRange])
    }

    private func parseManifest(fromOPFXML xml: String) -> [String: String] {
        let pattern = #"<item[^>]*id=["']([^"']+)["'][^>]*href=["']([^"']+)["'][^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return [:]
        }

        let ns = xml as NSString
        let matches = regex.matches(in: xml, options: [], range: NSRange(location: 0, length: ns.length))

        var result: [String: String] = [:]
        for match in matches {
            guard
                let idRange = Range(match.range(at: 1), in: xml),
                let hrefRange = Range(match.range(at: 2), in: xml)
            else {
                continue
            }

            let id = String(xml[idRange])
            let href = String(xml[hrefRange])

            let lowerHref = href.lowercased()
            if lowerHref.hasSuffix(".xhtml") || lowerHref.hasSuffix(".html") || lowerHref.hasSuffix(".htm") {
                result[id] = href
            }
        }

        return result
    }

    private func parseSpine(fromOPFXML xml: String) -> [String] {
        let pattern = #"<itemref[^>]*idref=["']([^"']+)["'][^>]*/?>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }

        let ns = xml as NSString
        let matches = regex.matches(in: xml, options: [], range: NSRange(location: 0, length: ns.length))

        return matches.compactMap { match in
            guard let range = Range(match.range(at: 1), in: xml) else { return nil }
            return String(xml[range])
        }
    }

    private func extractReadableText(fromMarkup markup: String) -> String {
        let bodyPattern = #"(?is)<body[^>]*>(.*?)</body>"#
        let body = firstCapture(in: markup, pattern: bodyPattern) ?? markup

        var text = body
        text = text.replacingOccurrences(of: #"(?is)<script[^>]*>.*?</script>"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?is)<style[^>]*>.*?</style>"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?is)<br\s*/?>"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?is)</p>"#, with: "\n\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?is)<[^>]+>"#, with: " ", options: .regularExpression)

        text = decodeHTMLEntities(text)
        text = text.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return nil
        }

        let ns = text as NSString
        guard
            let match = regex.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)),
            let range = Range(match.range(at: 1), in: text)
        else {
            return nil
        }

        return String(text[range])
    }

    private func decodeHTMLEntities(_ text: String) -> String {
        var result = text
        let named: [String: String] = [
            "&amp;": "&",
            "&lt;": "<",
            "&gt;": ">",
            "&quot;": "\"",
            "&#39;": "'",
            "&nbsp;": " ",
        ]

        for (entity, value) in named {
            result = result.replacingOccurrences(of: entity, with: value)
        }

        if let regex = try? NSRegularExpression(pattern: #"&#(\d+);"#, options: []) {
            let ns = result as NSString
            let matches = regex.matches(in: result, options: [], range: NSRange(location: 0, length: ns.length)).reversed()
            for match in matches {
                guard
                    let numberRange = Range(match.range(at: 1), in: result),
                    let scalarValue = UInt32(result[numberRange]),
                    let scalar = UnicodeScalar(scalarValue),
                    let fullRange = Range(match.range(at: 0), in: result)
                else {
                    continue
                }

                result.replaceSubrange(fullRange, with: String(scalar))
            }
        }

        return result
    }
}

enum BookImporterError: LocalizedError {
    case unsupportedFileType(String)
    case txtDecodingFailed
    case epubUnzipFailed(String)
    case epubMissingOPF
    case epubTextExtractionFailed
    case pdfOpenFailed
    case pdfTextExtractionFailed

    var errorDescription: String? {
        switch self {
        case .unsupportedFileType(let ext):
            return "Unsupported book file type: .\(ext)"
        case .txtDecodingFailed:
            return "Unable to decode .txt file as UTF-8"
        case .epubUnzipFailed(let reason):
            return "Failed to unzip .epub: \(reason)"
        case .epubMissingOPF:
            return "EPUB is missing content.opf metadata"
        case .epubTextExtractionFailed:
            return "Failed to extract readable text from EPUB"
        case .pdfOpenFailed:
            return "Unable to open PDF document"
        case .pdfTextExtractionFailed:
            return "Failed to extract text from PDF"
        }
    }
}
