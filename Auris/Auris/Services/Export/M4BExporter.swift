import AVFoundation
import CoreMedia
import Foundation

nonisolated enum M4BExportError: LocalizedError {
    case noAudio
    case readerFailed(String)
    case writerFailed(String)
    case cannotBuildChapterTrack

    var errorDescription: String? {
        switch self {
        case .noAudio: return "No generated chapter audio was found to export."
        case .readerFailed(let reason): return "Could not read the chapter audio: \(reason)"
        case .writerFailed(let reason): return "Could not write the audiobook file: \(reason)"
        case .cannotBuildChapterTrack: return "Could not create the chapter markers."
        }
    }
}

/// Joins chapter audio into a single audiobook file with QuickTime chapter markers, title, author and cover art.
nonisolated enum M4BExporter {
    struct Chapter {
        let title: String
        let url: URL
    }

    static func export(
        chapters: [Chapter],
        title: String,
        author: String,
        artwork: Data?,
        to destination: URL
    ) async throws {
        // 1. Concatenate the chapter files into one composition and remember where each chapter starts.
        let composition = AVMutableComposition()
        guard let compositionTrack = composition.addMutableTrack(
            withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid
        ) else { throw M4BExportError.noAudio }

        var cursor = CMTime.zero
        var markers: [(title: String, start: CMTime, duration: CMTime)] = []

        for chapter in chapters {
            let asset = AVURLAsset(url: chapter.url)
            guard let sourceTrack = try await asset.loadTracks(withMediaType: .audio).first else { continue }
            let duration = try await asset.load(.duration)
            guard duration.isValid, duration > .zero else { continue }

            try compositionTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: sourceTrack, at: cursor)
            markers.append((chapter.title, cursor, duration))
            cursor = CMTimeAdd(cursor, duration)
        }
        guard !markers.isEmpty else { throw M4BExportError.noAudio }

        // 2. Reader: decode to PCM. Writer: encode AAC plus a chapter text track.
        let reader = try AVAssetReader(asset: composition)
        let readerOutput = AVAssetReaderTrackOutput(
            track: compositionTrack,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ]
        )
        reader.add(readerOutput)

        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }

        // `.m4a` is the MPEG-4 audio container; the `.m4b` extension is what marks it as an audiobook.
        let writer = try AVAssetWriter(outputURL: destination, fileType: .m4a)

        let audioInput = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 24_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64_000,
            ]
        )

        guard let chapterFormat = makeChapterFormatDescription() else { throw M4BExportError.cannotBuildChapterTrack }
        let chapterInput = AVAssetWriterInput(mediaType: .text, outputSettings: nil, sourceFormatHint: chapterFormat)
        chapterInput.marksOutputTrackAsEnabled = false
        audioInput.addTrackAssociation(withTrackOf: chapterInput, type: AVAssetTrack.AssociationType.chapterList.rawValue)

        writer.add(audioInput)
        writer.add(chapterInput)
        writer.metadata = metadata(title: title, author: author, artwork: artwork)

        guard writer.startWriting() else {
            throw M4BExportError.writerFailed(writer.error?.localizedDescription ?? "could not start")
        }
        guard reader.startReading() else {
            writer.cancelWriting()
            throw M4BExportError.readerFailed(reader.error?.localizedDescription ?? "could not start")
        }
        writer.startSession(atSourceTime: .zero)

        // 3. Feed both inputs from their own callbacks so neither can starve the other.
        let group = DispatchGroup()
        let cancelFlag = LockedFlag()

        group.enter()
        let chapterSamples = markers.compactMap { marker in
            makeChapterSample(title: marker.title, start: marker.start, duration: marker.duration, format: chapterFormat)
        }
        let chapterQueue = DispatchQueue(label: "com.arpit.Auris.m4b.chapters")
        let pendingChapters = LockedQueue(chapterSamples)
        let chapterBox = UncheckedBox(chapterInput)
        chapterInput.requestMediaDataWhenReady(on: chapterQueue) {
            let input = chapterBox.value
            while input.isReadyForMoreMediaData {
                guard !cancelFlag.isSet, let sample = pendingChapters.pop() else {
                    input.markAsFinished()
                    group.leave()
                    return
                }
                input.append(sample)
            }
        }

        group.enter()
        let audioQueue = DispatchQueue(label: "com.arpit.Auris.m4b.audio")
        let audioBox = UncheckedBox(audioInput)
        let outputBox = UncheckedBox(readerOutput)
        audioInput.requestMediaDataWhenReady(on: audioQueue) {
            let input = audioBox.value
            while input.isReadyForMoreMediaData {
                if !cancelFlag.isSet, let buffer = outputBox.value.copyNextSampleBuffer() {
                    input.append(buffer)
                } else {
                    input.markAsFinished()
                    group.leave()
                    return
                }
            }
        }

        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                group.notify(queue: .global()) { continuation.resume() }
            }
        } onCancel: {
            // Only signal; the callbacks above stop appending and finish their inputs, after which
            // the writer is cancelled from this task. Cancelling mid-append from another thread crashes.
            cancelFlag.set()
        }

        if cancelFlag.isSet || Task.isCancelled {
            reader.cancelReading()
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: destination)
            throw CancellationError()
        }

        if reader.status == .failed {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: destination)
            throw M4BExportError.readerFailed(reader.error?.localizedDescription ?? "unknown error")
        }

        await writer.finishWriting()
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: destination)
            throw M4BExportError.writerFailed(writer.error?.localizedDescription ?? "unknown error")
        }
    }

    // MARK: - Metadata

    private static func metadata(title: String, author: String, artwork: Data?) -> [AVMetadataItem] {
        func item(_ identifier: AVMetadataIdentifier, _ value: NSCopying & NSObjectProtocol) -> AVMutableMetadataItem {
            let item = AVMutableMetadataItem()
            item.identifier = identifier
            item.value = value
            return item
        }

        var items: [AVMetadataItem] = [
            item(.commonIdentifierTitle, title as NSString),
            item(.commonIdentifierAlbumName, title as NSString),
            item(.commonIdentifierArtist, author as NSString),
        ]

        if let artwork {
            let cover = item(.commonIdentifierArtwork, artwork as NSData)
            cover.dataType = (artwork.starts(with: [0x89, 0x50, 0x4E, 0x47])
                ? kCMMetadataBaseDataType_PNG : kCMMetadataBaseDataType_JPEG) as String
            items.append(cover)
        }
        return items
    }

    // MARK: - Chapter text track

    /// 3GPP timed-text description. Every extension is required; a partial description is rejected by the writer.
    private static func makeChapterFormatDescription() -> CMFormatDescription? {
        let white: NSDictionary = [
            kCMTextFormatDescriptionColor_Red: 255, kCMTextFormatDescriptionColor_Green: 255,
            kCMTextFormatDescriptionColor_Blue: 255, kCMTextFormatDescriptionColor_Alpha: 255,
        ]
        let clear: NSDictionary = [
            kCMTextFormatDescriptionColor_Red: 0, kCMTextFormatDescriptionColor_Green: 0,
            kCMTextFormatDescriptionColor_Blue: 0, kCMTextFormatDescriptionColor_Alpha: 0,
        ]
        let extensions: NSDictionary = [
            kCMTextFormatDescriptionExtension_DisplayFlags: 0,
            kCMTextFormatDescriptionExtension_HorizontalJustification: 0,
            kCMTextFormatDescriptionExtension_VerticalJustification: 0,
            kCMTextFormatDescriptionExtension_BackgroundColor: clear,
            kCMTextFormatDescriptionExtension_DefaultTextBox: [
                kCMTextFormatDescriptionRect_Top: 0, kCMTextFormatDescriptionRect_Left: 0,
                kCMTextFormatDescriptionRect_Bottom: 0, kCMTextFormatDescriptionRect_Right: 0,
            ] as NSDictionary,
            kCMTextFormatDescriptionExtension_DefaultStyle: [
                kCMTextFormatDescriptionStyle_StartChar: 0, kCMTextFormatDescriptionStyle_EndChar: 0,
                kCMTextFormatDescriptionStyle_Font: 1, kCMTextFormatDescriptionStyle_FontFace: 0,
                kCMTextFormatDescriptionStyle_FontSize: 12, kCMTextFormatDescriptionStyle_ForegroundColor: white,
            ] as NSDictionary,
            kCMTextFormatDescriptionExtension_FontTable: ["1": "Helvetica"] as NSDictionary,
        ]

        var description: CMFormatDescription?
        let status = CMFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            mediaType: kCMMediaType_Text,
            mediaSubType: kCMTextFormatType_3GText,
            extensions: extensions,
            formatDescriptionOut: &description
        )
        return status == noErr ? description : nil
    }

    /// A text sample is a big-endian UInt16 length followed by the UTF-8 text.
    private static func makeChapterSample(
        title: String, start: CMTime, duration: CMTime, format: CMFormatDescription
    ) -> CMSampleBuffer? {
        let text = Array(title.utf8.prefix(Int(UInt16.max)))
        let payload = [UInt8(text.count >> 8), UInt8(text.count & 0xFF)] + text

        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: payload.count,
            blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
            dataLength: payload.count, flags: 0, blockBufferOut: &block
        ) == kCMBlockBufferNoErr, let block else { return nil }

        guard CMBlockBufferReplaceDataBytes(
            with: payload, blockBuffer: block, offsetIntoDestination: 0, dataLength: payload.count
        ) == kCMBlockBufferNoErr else { return nil }

        var timing = CMSampleTimingInfo(duration: duration, presentationTimeStamp: start, decodeTimeStamp: .invalid)
        var size = payload.count
        var sample: CMSampleBuffer?
        guard CMSampleBufferCreate(
            allocator: kCFAllocatorDefault, dataBuffer: block, dataReady: true, makeDataReadyCallback: nil,
            refcon: nil, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 1,
            sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample
        ) == noErr else { return nil }
        return sample
    }
}

/// A tiny thread-safe FIFO used to hand prepared samples to a dispatch-queue callback.
private nonisolated final class LockedQueue<Element>: @unchecked Sendable {
    private var items: [Element]
    private let lock = NSLock()

    init(_ items: [Element]) {
        self.items = items
    }

    func pop() -> Element? {
        lock.lock()
        defer { lock.unlock() }
        return items.isEmpty ? nil : items.removeFirst()
    }
}

/// Wraps AVFoundation objects that are only touched from one dispatch queue at a time.
private nonisolated struct UncheckedBox<Value>: @unchecked Sendable {
    let value: Value

    init(_ value: Value) {
        self.value = value
    }
}

private nonisolated final class LockedFlag: @unchecked Sendable {
    private var value = false
    private let lock = NSLock()

    var isSet: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set() {
        lock.lock()
        value = true
        lock.unlock()
    }
}
