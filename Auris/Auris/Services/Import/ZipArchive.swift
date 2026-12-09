import Compression
import Foundation

/// Minimal in-process ZIP reader (stored + deflate), enough for EPUB containers.
/// Avoids shelling out to `/usr/bin/unzip`, which is unreliable inside the app sandbox.
nonisolated struct ZipArchive {
    enum ZipError: LocalizedError {
        case notAZip
        case unsupported(String)
        case corrupt(String)
        case entryNotFound(String)

        var errorDescription: String? {
            switch self {
            case .notAZip: return "The file is not a valid ZIP/EPUB archive."
            case .unsupported(let reason): return "Unsupported archive: \(reason)."
            case .corrupt(let reason): return "The archive is damaged: \(reason)."
            case .entryNotFound(let name): return "The archive has no entry named \(name)."
            }
        }
    }

    private struct Entry {
        let method: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    private let data: Data
    private let entries: [String: Entry]

    var entryNames: [String] { Array(entries.keys) }

    init(url: URL) throws {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        self.data = data

        guard let eocd = Self.findEndOfCentralDirectory(in: data) else { throw ZipError.notAZip }
        guard let entryCount = data.u16(at: eocd + 10),
            let directoryOffset = data.u32(at: eocd + 16)
        else { throw ZipError.corrupt("truncated directory") }

        if entryCount == 0xFFFF || directoryOffset == 0xFFFF_FFFF {
            throw ZipError.unsupported("ZIP64")
        }

        var entries: [String: Entry] = [:]
        var cursor = Int(directoryOffset)

        for _ in 0..<Int(entryCount) {
            guard data.u32(at: cursor) == 0x0201_4B50,
                let method = data.u16(at: cursor + 10),
                let compressedSize = data.u32(at: cursor + 20),
                let uncompressedSize = data.u32(at: cursor + 24),
                let nameLength = data.u16(at: cursor + 28),
                let extraLength = data.u16(at: cursor + 30),
                let commentLength = data.u16(at: cursor + 32),
                let localOffset = data.u32(at: cursor + 42)
            else { throw ZipError.corrupt("bad directory entry") }

            let nameStart = cursor + 46
            guard nameStart + Int(nameLength) <= data.count else { throw ZipError.corrupt("bad entry name") }
            let nameData = data.subdata(in: nameStart..<(nameStart + Int(nameLength)))
            let name = String(data: nameData, encoding: .utf8) ?? String(decoding: nameData, as: UTF8.self)

            entries[name] = Entry(
                method: method,
                compressedSize: Int(compressedSize),
                uncompressedSize: Int(uncompressedSize),
                localHeaderOffset: Int(localOffset)
            )
            cursor = nameStart + Int(nameLength) + Int(extraLength) + Int(commentLength)
        }

        self.entries = entries
    }

    func contains(_ name: String) -> Bool {
        entries[name] != nil
    }

    func read(_ name: String) throws -> Data {
        guard let entry = entries[name] else { throw ZipError.entryNotFound(name) }
        guard entry.uncompressedSize > 0 else { return Data() }

        let header = entry.localHeaderOffset
        guard data.u32(at: header) == 0x0403_4B50,
            let nameLength = data.u16(at: header + 26),
            let extraLength = data.u16(at: header + 28)
        else { throw ZipError.corrupt("bad local header for \(name)") }

        let start = header + 30 + Int(nameLength) + Int(extraLength)
        let end = start + entry.compressedSize
        guard start >= 0, end <= data.count else { throw ZipError.corrupt("entry \(name) is truncated") }

        let payload = data.subdata(in: start..<end)

        switch entry.method {
        case 0:
            return payload
        case 8:
            var output = [UInt8](repeating: 0, count: entry.uncompressedSize)
            let written = payload.withUnsafeBytes { source -> Int in
                guard let sourceBase = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return output.withUnsafeMutableBufferPointer { destination in
                    guard let destinationBase = destination.baseAddress else { return 0 }
                    return compression_decode_buffer(
                        destinationBase, destination.count,
                        sourceBase, payload.count,
                        nil, COMPRESSION_ZLIB
                    )
                }
            }
            guard written == entry.uncompressedSize else { throw ZipError.corrupt("could not inflate \(name)") }
            return Data(output)
        default:
            throw ZipError.unsupported("compression method \(entry.method)")
        }
    }

    private static func findEndOfCentralDirectory(in data: Data) -> Int? {
        guard data.count >= 22 else { return nil }
        let lowerBound = max(0, data.count - 22 - 65_535)
        var index = data.count - 22
        while index >= lowerBound {
            if data.u32(at: index) == 0x0605_4B50 { return index }
            index -= 1
        }
        return nil
    }
}

private extension Data {
    nonisolated func u16(at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= count else { return nil }
        return UInt16(self[startIndex + offset]) | UInt16(self[startIndex + offset + 1]) << 8
    }

    nonisolated func u32(at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= count else { return nil }
        let base = startIndex + offset
        return UInt32(self[base]) | UInt32(self[base + 1]) << 8 | UInt32(self[base + 2]) << 16 | UInt32(self[base + 3]) << 24
    }
}
