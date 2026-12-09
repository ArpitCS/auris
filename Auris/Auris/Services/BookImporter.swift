import Foundation
import PDFKit

nonisolated struct ImportedChapter {
    let title: String
    let text: String
}

/// The result of importing a manuscript. EPUBs with a usable table of contents provide `chapters`;
/// other formats provide flat `text` that `ChapterSplitter` divides heuristically.
nonisolated struct ImportedBook {
    var title: String?
    var author: String?
    var text: String
    var chapters: [ImportedChapter]?
}

nonisolated struct BookImporter {
    func importBook(from url: URL) throws -> ImportedBook {
        switch url.pathExtension.lowercased() {
        case "txt":
            return try importTXT(from: url)
        case "epub":
            return try EPUBReader().read(from: url)
        case "pdf":
            return try importPDF(from: url)
        default:
            throw BookImporterError.unsupportedFileType(url.pathExtension)
        }
    }

    /// Cheap title/author lookup used to prefill the new-book form.
    func metadata(from url: URL) -> (title: String?, author: String?) {
        switch url.pathExtension.lowercased() {
        case "epub":
            return EPUBReader().metadata(from: url)
        case "txt":
            guard let handle = try? FileHandle(forReadingFrom: url),
                let head = try? handle.read(upToCount: 6000),
                let text = Self.decodeText(head)
            else { return (nil, nil) }
            let result = GutenbergCleaner.clean(text + "\n*** START OF THE PROJECT GUTENBERG EBOOK ***\n")
            return (result.title, result.author)
        default:
            return (nil, nil)
        }
    }

    // MARK: - TXT

    private func importTXT(from url: URL) throws -> ImportedBook {
        let data = try Data(contentsOf: url)
        guard let text = Self.decodeText(data) else { throw BookImporterError.txtDecodingFailed }

        let cleaned = GutenbergCleaner.clean(text)
        return ImportedBook(title: cleaned.title, author: cleaned.author, text: cleaned.text, chapters: nil)
    }

    private static func decodeText(_ data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            return String(data: data, encoding: .utf16)
        }
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        if let windows = String(data: data, encoding: .windowsCP1252) { return windows }
        return String(data: data, encoding: .isoLatin1)
    }

    // MARK: - PDF

    private func importPDF(from url: URL) throws -> ImportedBook {
        guard let document = PDFDocument(url: url) else {
            throw BookImporterError.pdfOpenFailed
        }

        var pages: [String] = []
        pages.reserveCapacity(document.pageCount)
        for pageIndex in 0..<document.pageCount {
            if let text = document.page(at: pageIndex)?.string { pages.append(text) }
        }

        let text = PageTextCleaner.clean(pages: pages)
        guard !text.isEmpty else { throw BookImporterError.pdfTextExtractionFailed }

        let attributes = document.documentAttributes
        let title = (attributes?[PDFDocumentAttribute.titleAttribute] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let author = (attributes?[PDFDocumentAttribute.authorAttribute] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return ImportedBook(
            title: (title?.isEmpty ?? true) ? nil : title,
            author: (author?.isEmpty ?? true) ? nil : author,
            text: text,
            chapters: nil
        )
    }
}

nonisolated enum BookImporterError: LocalizedError {
    case unsupportedFileType(String)
    case txtDecodingFailed
    case epubMissingOPF
    case epubTextExtractionFailed
    case pdfOpenFailed
    case pdfTextExtractionFailed

    var errorDescription: String? {
        switch self {
        case .unsupportedFileType(let ext):
            return "Unsupported book file type: .\(ext)"
        case .txtDecodingFailed:
            return "Unable to read this text file. Try saving it as UTF-8."
        case .epubMissingOPF:
            return "This EPUB is missing its package file and can't be read."
        case .epubTextExtractionFailed:
            return "No readable text was found in this EPUB."
        case .pdfOpenFailed:
            return "Unable to open PDF document"
        case .pdfTextExtractionFailed:
            return "No selectable text was found in this PDF. It may be a scanned image."
        }
    }
}
