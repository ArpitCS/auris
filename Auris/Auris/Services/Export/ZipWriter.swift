import Foundation

/// Writes a ZIP archive in-process using the "stored" method (no compression).
/// Used for chapter audio, which is already compressed AAC, so there is nothing to gain from deflate.
/// Avoids shelling out to `/usr/bin/zip`, which is unreliable inside the app sandbox.
nonisolated struct ZipWriter {
    enum ZipWriterError: LocalizedError {
        case tooLarge
        case cannotCreate(String)

        var errorDescription: String? {
            switch self {
            case .tooLarge: return "The export is larger than 4 GB, which the ZIP format used here cannot hold."
            case .cannotCreate(let path): return "Could not create the file at \(path)."
            }
        }
    }

    struct Source {
        let entryName: String
        let fileURL: URL
    }

    private struct DirectoryRecord {
        let name: [UInt8]
        let crc: UInt32
        let size: UInt32
        let offset: UInt32
        let dosTime: UInt16
        let dosDate: UInt16
    }

    static func write(_ sources: [Source], to destination: URL) throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        guard fileManager.createFile(atPath: destination.path, contents: nil) else {
            throw ZipWriterError.cannotCreate(destination.path)
        }

        let output = try FileHandle(forWritingTo: destination)
        var succeeded = false
        defer {
            try? output.close()
            if !succeeded { try? fileManager.removeItem(at: destination) }
        }

        let (dosTime, dosDate) = dosTimestamp(for: Date())
        var records: [DirectoryRecord] = []
        var offset: UInt64 = 0

        for source in sources {
            let name = Array(source.entryName.utf8)
            let size = try fileSize(of: source.fileURL)
            guard offset <= UInt64(UInt32.max), size <= UInt64(UInt32.max) else { throw ZipWriterError.tooLarge }

            let crc = try crc32(of: source.fileURL)

            var header = Data()
            header.append(le32(0x0403_4B50))
            header.append(le16(20))                 // version needed
            header.append(le16(0x0800))             // flags: UTF-8 names
            header.append(le16(0))                  // method: stored
            header.append(le16(dosTime))
            header.append(le16(dosDate))
            header.append(le32(crc))
            header.append(le32(UInt32(size)))       // compressed size
            header.append(le32(UInt32(size)))       // uncompressed size
            header.append(le16(UInt16(name.count)))
            header.append(le16(0))                  // extra length
            header.append(contentsOf: name)
            try output.write(contentsOf: header)

            try copy(source.fileURL, to: output)

            records.append(DirectoryRecord(
                name: name, crc: crc, size: UInt32(size), offset: UInt32(offset), dosTime: dosTime, dosDate: dosDate
            ))
            offset += UInt64(header.count) + size
        }

        guard offset <= UInt64(UInt32.max) else { throw ZipWriterError.tooLarge }

        var directory = Data()
        for record in records {
            directory.append(le32(0x0201_4B50))
            directory.append(le16(20))              // version made by
            directory.append(le16(20))              // version needed
            directory.append(le16(0x0800))
            directory.append(le16(0))
            directory.append(le16(record.dosTime))
            directory.append(le16(record.dosDate))
            directory.append(le32(record.crc))
            directory.append(le32(record.size))
            directory.append(le32(record.size))
            directory.append(le16(UInt16(record.name.count)))
            directory.append(le16(0))               // extra
            directory.append(le16(0))               // comment
            directory.append(le16(0))               // disk number
            directory.append(le16(0))               // internal attributes
            directory.append(le32(0))               // external attributes
            directory.append(le32(record.offset))
            directory.append(contentsOf: record.name)
        }

        var end = Data()
        end.append(le32(0x0605_4B50))
        end.append(le16(0))
        end.append(le16(0))
        end.append(le16(UInt16(records.count)))
        end.append(le16(UInt16(records.count)))
        end.append(le32(UInt32(directory.count)))
        end.append(le32(UInt32(offset)))
        end.append(le16(0))

        try output.write(contentsOf: directory)
        try output.write(contentsOf: end)
        succeeded = true
    }

    // MARK: - Helpers

    private static let chunkSize = 1 << 20

    private static func copy(_ url: URL, to output: FileHandle) throws {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        while let chunk = try input.read(upToCount: chunkSize), !chunk.isEmpty {
            try output.write(contentsOf: chunk)
        }
    }

    private static func fileSize(of url: URL) throws -> UInt64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes[.size] as? NSNumber)?.uint64Value ?? 0
    }

    private static func crc32(of url: URL) throws -> UInt32 {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }

        var crc: UInt32 = 0xFFFF_FFFF
        while let chunk = try input.read(upToCount: chunkSize), !chunk.isEmpty {
            chunk.withUnsafeBytes { bytes in
                for byte in bytes {
                    crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
                }
            }
        }
        return ~crc
    }

    private static let crcTable: [UInt32] = (0..<256).map { index -> UInt32 in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = value & 1 == 1 ? (0xEDB8_8320 ^ (value >> 1)) : (value >> 1)
        }
        return value
    }

    private static func dosTimestamp(for date: Date) -> (UInt16, UInt16) {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = max((parts.year ?? 1980) - 1980, 0)
        let time = UInt16(((parts.hour ?? 0) << 11) | ((parts.minute ?? 0) << 5) | ((parts.second ?? 0) / 2))
        let day = UInt16((year << 9) | ((parts.month ?? 1) << 5) | (parts.day ?? 1))
        return (time, day)
    }

    private static func le16(_ value: UInt16) -> Data {
        Data([UInt8(value & 0xFF), UInt8(value >> 8)])
    }

    private static func le32(_ value: UInt32) -> Data {
        Data([UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8(value >> 24)])
    }
}
