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

    /// Re-roots a file URL stored inside the app's data folder onto the current container.
    ///
    /// Absolute paths saved in `library.json` break if the container location changes (reinstall,
    /// different signing identity). Anything under `.../Application Support/Auris/` is rebuilt from
    /// its relative part; other URLs are returned unchanged.
    static func rebased(_ url: URL) -> URL {
        guard url.isFileURL else { return url }
        let marker = "/Application Support/Auris/"
        guard let range = url.path.range(of: marker, options: .backwards) else { return url }

        let relativePath = String(url.path[range.upperBound...])
        guard !relativePath.isEmpty else { return url }
        return appSupportDirectory.appendingPathComponent(relativePath)
    }
}
