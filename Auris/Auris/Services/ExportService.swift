import AppKit
import Foundation
import UniformTypeIdentifiers

enum ExportFormat {
    /// One audiobook file with chapter markers, title, author and cover.
    case m4b
    /// A folder of per-chapter audio files in a ZIP.
    case zip

    var fileExtension: String {
        switch self {
        case .m4b: return "m4b"
        case .zip: return "zip"
        }
    }

    var contentType: UTType {
        switch self {
        case .m4b: return UTType(filenameExtension: "m4b") ?? .mpeg4Audio
        case .zip: return .zip
        }
    }

    var menuTitle: String {
        switch self {
        case .m4b: return "Audiobook (.m4b) with chapters"
        case .zip: return "Chapter files (.zip)"
        }
    }
}

enum ExportError: LocalizedError {
    case nothingToExport

    var errorDescription: String? {
        switch self {
        case .nothingToExport:
            return "No completed chapter audio was found. Generate at least one chapter first."
        }
    }
}

@MainActor
final class ExportService {
    static let shared = ExportService()

    private init() {}

    // MARK: - UI entry point

    /// Shows a save panel (with a format picker) and exports `audiobook` to the chosen location.
    func presentExportPanel(for audiobook: Audiobook) {
        let chooser = FormatChooser(initial: .m4b, baseName: Self.sanitizedFileName(audiobook.title))

        let panel = NSSavePanel()
        panel.prompt = "Export"
        panel.message = "Choose how to export \u{201C}\(audiobook.title)\u{201D}."
        panel.canCreateDirectories = true
        chooser.attach(to: panel)

        guard panel.runModal() == .OK, let url = panel.url else { return }

        let format = chooser.format
        ToastManager.shared.showToast(message: "Exporting\u{2026}", style: .success)

        Task {
            do {
                try await export(audiobook: audiobook, to: url, format: format)
                ToastManager.shared.showToast(message: "Export completed.", style: .success)
            } catch is CancellationError {
                return
            } catch {
                ToastManager.shared.showToast(message: "Export failed: \(error.localizedDescription)", style: .error)
            }
        }
    }

    // MARK: - Export

    func export(audiobook: Audiobook, to destinationURL: URL, format: ExportFormat) async throws {
        let chapters = audiobook.chapters
            .sorted { $0.index < $1.index }
            .compactMap { chapter -> ExportChapter? in
                guard chapter.generationStatus == .completed,
                    let url = chapter.audioFileURL,
                    FileManager.default.fileExists(atPath: url.path)
                else { return nil }
                return ExportChapter(index: chapter.index, title: Self.displayTitle(for: chapter), url: url)
            }
        guard !chapters.isEmpty else { throw ExportError.nothingToExport }

        let title = audiobook.title
        let author = audiobook.author
        let coverURL = audiobook.coverImageURL

        try await Task.detached(priority: .userInitiated) {
            switch format {
            case .m4b:
                try await M4BExporter.export(
                    chapters: chapters.map { M4BExporter.Chapter(title: $0.title, url: $0.url) },
                    title: title,
                    author: author,
                    artwork: coverURL.flatMap(Self.artworkData(from:)),
                    to: destinationURL
                )
            case .zip:
                let folder = Self.sanitizedFileName(title)
                let sources = chapters.map { chapter in
                    ZipWriter.Source(
                        entryName: String(
                            format: "%@/%03d_%@.%@", folder, chapter.index + 1,
                            Self.sanitizedFileName(chapter.title), chapter.url.pathExtension
                        ),
                        fileURL: chapter.url
                    )
                }
                try ZipWriter.write(sources, to: destinationURL)
            }
        }.value
    }

    // MARK: - Helpers

    private struct ExportChapter: Sendable {
        let index: Int
        let title: String
        let url: URL
    }

    nonisolated private static func displayTitle(for chapter: Chapter) -> String {
        let trimmed = chapter.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Chapter \(chapter.index + 1)" : trimmed
    }

    nonisolated private static func sanitizedFileName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        let cleaned = name.components(separatedBy: invalid).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Audiobook" : cleaned
    }

    /// Cover art must be JPEG or PNG for the audiobook file; other formats are converted to PNG.
    nonisolated private static func artworkData(from url: URL) -> Data? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) || data.starts(with: [0xFF, 0xD8, 0xFF]) { return data }

        guard let image = NSImage(data: data), let tiff = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff)
        else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }
}

/// Drives the format pop-up shown in the save panel and keeps the file extension in sync.
@MainActor
private final class FormatChooser: NSObject {
    private let formats: [ExportFormat] = [.m4b, .zip]
    private let baseName: String
    private weak var panel: NSSavePanel?
    private let popUp = NSPopUpButton(frame: .zero, pullsDown: false)

    private(set) var format: ExportFormat

    init(initial: ExportFormat, baseName: String) {
        self.format = initial
        self.baseName = baseName
        super.init()
    }

    func attach(to panel: NSSavePanel) {
        self.panel = panel

        let label = NSTextField(labelWithString: "Format:")
        popUp.addItems(withTitles: formats.map(\.menuTitle))
        popUp.target = self
        popUp.action = #selector(formatChanged)
        popUp.sizeToFit()

        let stack = NSStackView(views: [label, popUp])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        panel.accessoryView = stack

        apply()
    }

    @objc private func formatChanged() {
        format = formats[max(popUp.indexOfSelectedItem, 0)]
        apply()
    }

    private func apply() {
        panel?.allowedContentTypes = [format.contentType]
        panel?.nameFieldStringValue = "\(baseName).\(format.fileExtension)"
    }
}
