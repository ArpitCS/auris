import Combine
import Foundation

@MainActor
final class DataStore: ObservableObject {
    static let shared = DataStore()

    @Published private(set) var audiobooks: [Audiobook] = []
    @Published private(set) var voiceProfiles: [VoiceProfile] = []
    @Published private(set) var settings = AppSettings(
        defaultVoiceProfileID: nil,
        defaultBindingColor: "#8B4513",
        modelIsDownloaded: false,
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
        audiobooks.removeAll { $0.id == id }
        saveLibrary()
    }

    func addVoiceProfile(_ profile: VoiceProfile) {
        voiceProfiles.append(profile)
        saveLibrary()
    }

    func deleteVoiceProfile(id: UUID) {
        voiceProfiles.removeAll { $0.id == id }

        audiobooks = audiobooks.map { book in
            guard book.voiceProfileID == id else {
                return book
            }

            return Audiobook(
                id: book.id,
                title: book.title,
                author: book.author,
                coverColor: book.coverColor,
                coverImageURL: book.coverImageURL,
                sourceFileURL: book.sourceFileURL,
                chapters: book.chapters,
                voiceProfileID: nil,
                createdAt: book.createdAt,
                lastOpenedAt: book.lastOpenedAt
            )
        }

        if settings.defaultVoiceProfileID == id {
            settings = AppSettings(
                defaultVoiceProfileID: nil,
                defaultBindingColor: settings.defaultBindingColor,
                modelIsDownloaded: settings.modelIsDownloaded,
                modelVersion: settings.modelVersion,
                readingFontSizePreference: settings.readingFontSizePreference,
                openAtLoginEnabled: settings.openAtLoginEnabled
            )
        }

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

    func voiceProfilesDirectory() -> URL {
        Persistence.audioCacheDirectory.appendingPathComponent("voice-profiles", isDirectory: true)
    }

    private func loadLibrary() {
        let libraryURL = Persistence.libraryJSONPath
        guard fileManager.fileExists(atPath: libraryURL.path) else {
            return
        }

        do {
            let data = try Data(contentsOf: libraryURL)
            let decoded = try JSONDecoder().decode(LibraryPayload.self, from: data)
            audiobooks = decoded.audiobooks
            voiceProfiles = decoded.voiceProfiles
            settings = decoded.settings
        } catch {
            print("Failed to load library.json: \(error)")
        }
    }

    private func saveLibrary() {
        let payload = LibraryPayload(
            audiobooks: audiobooks,
            voiceProfiles: voiceProfiles,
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
            try fileManager.createDirectory(at: voiceProfilesDirectory(), withIntermediateDirectories: true)
        } catch {
            print("Failed to create persistence directories: \(error)")
        }
    }
}

private struct LibraryPayload: Codable, Hashable, Sendable {
    let audiobooks: [Audiobook]
    let voiceProfiles: [VoiceProfile]
    let settings: AppSettings
}
