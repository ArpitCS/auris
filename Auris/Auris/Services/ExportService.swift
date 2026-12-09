import AVFoundation
import AppKit

enum ExportFormat {
    case zip
    case m4b
}

@MainActor
final class ExportService {
    static let shared = ExportService()

    private init() {}

    func export(audiobook: Audiobook, to destinationURL: URL, format: ExportFormat) async throws {
        switch format {
        case .zip:
            try await exportAsZip(audiobook: audiobook, destinationURL: destinationURL)
        case .m4b:
            try await exportAsM4B(audiobook: audiobook, destinationURL: destinationURL)
        }
    }

    private func exportAsZip(audiobook: Audiobook, destinationURL: URL) async throws {
        let fileManager = FileManager.default
        let tempDir = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        
        // Create a root folder with the audiobook title within the zip
        let safeTitle = audiobook.title.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        let bookDir = tempDir.appendingPathComponent(safeTitle.isEmpty ? "Audiobook" : safeTitle, isDirectory: true)

        try fileManager.createDirectory(at: bookDir, withIntermediateDirectories: true)

        var hasAudioFiles = false
        for chapter in audiobook.chapters {
            if chapter.generationStatus == .completed, let audioURL = chapter.audioFileURL, fileManager.fileExists(atPath: audioURL.path) {
                // Ensure proper three-digit padding for ordering (e.g., 001_ChapterTitle.m4a)
                let paddedIndex = String(format: "%03d", chapter.index + 1)
                let safeChapterTitle = chapter.title.replacingOccurrences(of: "/", with: "-")
                let destName = "\(paddedIndex)_\(safeChapterTitle).\(audioURL.pathExtension)"
                let destPath = bookDir.appendingPathComponent(destName)
                
                try fileManager.copyItem(at: audioURL, to: destPath)
                hasAudioFiles = true
            }
        }

        guard hasAudioFiles else {
            throw NSError(domain: "ExportError", code: 1, userInfo: [NSLocalizedDescriptionKey: "No completed chapter audio files found to export."])
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        // -r recursive, -j junk paths (but here we want the folder structure we just created, so `.` recursively relative to tempDir)
        // Actually, cd into tempDir and zip the `bookDir` folder:
        process.currentDirectoryURL = tempDir
        process.arguments = ["-r", destinationURL.path, bookDir.lastPathComponent]

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            throw NSError(domain: "ExportError", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "Failed to create zip file."])
        }

        try? fileManager.removeItem(at: tempDir)
    }

    private func exportAsM4B(audiobook: Audiobook, destinationURL: URL) async throws {
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw NSError(domain: "ExportError", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not create composition track."])
        }

        var currentTime = CMTime.zero
        let fileManager = FileManager.default
        var hasAudioFiles = false

        for chapter in audiobook.chapters {
            if chapter.generationStatus == .completed, let audioURL = chapter.audioFileURL, fileManager.fileExists(atPath: audioURL.path) {
                let asset = AVURLAsset(url: audioURL)
                guard let assetTrack = try await asset.loadTracks(withMediaType: .audio).first else { continue }
                
                let duration = try await asset.load(.duration)
                try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: assetTrack, at: currentTime)
                currentTime = CMTimeAdd(currentTime, duration)
                hasAudioFiles = true
            }
        }

        guard hasAudioFiles else {
             throw NSError(domain: "ExportError", code: 1, userInfo: [NSLocalizedDescriptionKey: "No completed chapter audio files found to export."])
        }

        // Add metadata to the composition
        let titleItem = AVMutableMetadataItem()
        titleItem.identifier = .commonIdentifierTitle
        titleItem.value = audiobook.title as NSString
        titleItem.extendedLanguageTag = "und"

        let authorItem = AVMutableMetadataItem()
        authorItem.identifier = .commonIdentifierArtist
        authorItem.value = audiobook.author as NSString
        authorItem.extendedLanguageTag = "und"

        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "ExportError", code: 3, userInfo: [NSLocalizedDescriptionKey: "Could not create export session."])
        }

        // We use AppleM4A preset and outputFileType = .m4a, but the destination URL uses .m4b extension which is natively supported.
        exportSession.metadata = [titleItem, authorItem]

        if #available(macOS 15.0, *) {
            try await exportSession.export(to: destinationURL, as: .m4a)
        } else {
            exportSession.outputURL = destinationURL
            exportSession.outputFileType = .m4a
            await exportSession.export()

            if let error = exportSession.error {
                throw error
            }
            
            if exportSession.status != .completed {
                throw NSError(domain: "ExportError", code: 4, userInfo: [NSLocalizedDescriptionKey: "Export session failed with unknown error."])
            }
        }
    }
}
