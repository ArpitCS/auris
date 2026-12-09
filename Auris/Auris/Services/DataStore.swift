import Combine
import Foundation

@MainActor
final class DataStore: ObservableObject {
    static let shared = DataStore()

    @Published private(set) var audiobooks: [Audiobook] = []
    @Published private(set) var settings = AppSettings(
        defaultBindingColor: "#8B4513",
        modelVersion: nil,
        readingFontSizePreference: .medium,
        openAtLoginEnabled: false
    )

    private let writeQueue = DispatchQueue(label: "com.auris.datastore.write", qos: .utility)
    private let fileManager = FileManager.default

    private init() {
        ensureDirectoriesExist()
        loadLibrary()
    }

    func addAudiobook(_ book: Audiobook) {
        audiobooks.append(book)
        saveLibrary()
    }

    func updateAudiobook(_ book: Audiobook) {
        guard let index = audiobooks.firstIndex(where: { $0.id == book.id }) else {
            return
        }

        audiobooks[index] = book
        saveLibrary()
    }

    func deleteAudiobook(id: UUID) {
        AudioPlayerService.shared.stopIfPlaying(bookID: id)
        audiobooks.removeAll { $0.id == id }
        saveLibrary()
    }

    func updateSettings(_ settings: AppSettings) {
        self.settings = settings
        saveLibrary()
    }

    func chapterAudioDirectory(for audiobookID: UUID) -> URL {
        Persistence.audioCacheDirectory
            .appendingPathComponent("chapters", isDirectory: true)
            .appendingPathComponent(audiobookID.uuidString, isDirectory: true)
    }

    private func loadLibrary() {
        let libraryURL = Persistence.libraryJSONPath
        guard fileManager.fileExists(atPath: libraryURL.path) else {
            return
        }

        do {
            let data = try Data(contentsOf: libraryURL)
            let decoded = try JSONDecoder().decode(LibraryPayload.self, from: data)
            audiobooks = decoded.audiobooks.map { $0.rebasingPaths() }
            settings = decoded.settings
        } catch {
            print("Failed to load library.json: \(error)")
        }
    }

    private func saveLibrary() {
        let payload = LibraryPayload(
            audiobooks: audiobooks,
            settings: settings
        )
        let libraryURL = Persistence.libraryJSONPath

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(payload)
            
            writeQueue.async {
                do {
                    try data.write(to: libraryURL, options: .atomic)
                } catch {
                    print("Failed to save library.json: \(error)")
                }
            }
        } catch {
            print("Failed to encode library.json: \(error)")
        }
    }

    private func ensureDirectoriesExist() {
        do {
            try fileManager.createDirectory(at: Persistence.appSupportDirectory, withIntermediateDirectories: true)
            try fileManager.createDirectory(at: Persistence.audioCacheDirectory, withIntermediateDirectories: true)
            try fileManager.createDirectory(
                at: Persistence.audioCacheDirectory.appendingPathComponent("chapters", isDirectory: true),
                withIntermediateDirectories: true
            )
        } catch {
            print("Failed to create persistence directories: \(error)")
        }
    }
}

private struct LibraryPayload: Codable, Hashable, Sendable {
    let audiobooks: [Audiobook]
    let settings: AppSettings
}
