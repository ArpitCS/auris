import Foundation

nonisolated enum Persistence {
    static var appSupportDirectory: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return root.appendingPathComponent("Auris", isDirectory: true)
    }

    static var libraryJSONPath: URL {
        appSupportDirectory.appendingPathComponent("library.json", isDirectory: false)
    }

    static var audioCacheDirectory: URL {
        appSupportDirectory.appendingPathComponent("AudioCache", isDirectory: true)
    }

    static var modelsDirectory: URL {
        appSupportDirectory.appendingPathComponent("Models", isDirectory: true)
    }
}
