import AVFoundation
import Combine
import AppKit
import Foundation
import MediaPlayer

/// What the shared player is currently playing, resolved from the library by audio file URL.
struct NowPlaying: Equatable {
    let bookID: UUID
    let chapterID: UUID
    let bookTitle: String
    let author: String
    let chapterTitle: String
    let coverImageURL: URL?
    let coverColorHex: String
}

@MainActor
final class AudioPlayerService: ObservableObject {
    /// One player for the whole app so audio keeps going when the user leaves the reader.
    static let shared = AudioPlayerService()

    @Published private(set) var nowPlaying: NowPlaying?
    @Published var isPlaying: Bool = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var playbackRate: Float = 1.0
    @Published var currentURL: URL?

    private let availableRates: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?

    private var orderedURLs: [URL] = []
    private var currentIndex: Int?
    private var preloadedPlayerItem: AVPlayerItem?

    private var lastProgressSave = Date.distantPast
    private var remoteCommandsRegistered = false

    init() {
        registerRemoteCommands()
    }

    deinit {
        if let timeObserver {
            player?.removeTimeObserver(timeObserver)
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
    }

    func setQueue(urls: [URL], currentURL: URL?) {
        orderedURLs = urls
        if let currentURL {
            currentIndex = orderedURLs.firstIndex(of: currentURL)
        } else {
            currentIndex = nil
        }
        preloadedPlayerItem = nil
    }

    func play(url: URL, startAt: Double = 0, autoplay: Bool = true) {
        if playerURL == url, startAt == 0, autoplay {
            player?.playImmediately(atRate: playbackRate)
            isPlaying = true
            currentURL = url
            return
        }

        currentIndex = orderedURLs.firstIndex(of: url)

        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = true

        cleanupObservers()
        self.player = player
        attachObservers(for: item)
        currentURL = url
        preloadedPlayerItem = nil

        updateNowPlaying(for: url)
        if startAt > 0 {
            player.seek(to: CMTime(seconds: startAt, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            currentTime = startAt
        }
        if autoplay {
            player.playImmediately(atRate: playbackRate)
            isPlaying = true
        } else {
            isPlaying = false
        }
        saveProgress(force: true)
        publishSystemNowPlaying()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        saveProgress(force: true)
        publishSystemNowPlaying()
    }

    /// Unloads the player if it is playing a chapter of `bookID` (e.g. the book was deleted).
    func stopIfPlaying(bookID: UUID) {
        guard nowPlaying?.bookID == bookID else { return }
        player?.pause()
        cleanupObservers()
        player = nil
        isPlaying = false
        currentURL = nil
        currentTime = 0
        duration = 0
        nowPlaying = nil
        orderedURLs = []
        currentIndex = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func resume() {
        guard player != nil else { return }
        player?.playImmediately(atRate: playbackRate)
        isPlaying = true
        publishSystemNowPlaying()
    }

    /// Next chapter in the queue, if there is one.
    func nextChapter() {
        guard let currentIndex, orderedURLs.indices.contains(currentIndex + 1) else { return }
        play(url: orderedURLs[currentIndex + 1])
    }

    /// Restarts the chapter if more than 3 s in, otherwise goes to the previous chapter.
    func previousChapter() {
        if currentTime > 3 || currentIndex == nil || currentIndex == 0 {
            seek(to: 0)
            return
        }
        if let currentIndex { play(url: orderedURLs[currentIndex - 1]) }
    }

    var hasNextChapter: Bool {
        guard let currentIndex else { return false }
        return orderedURLs.indices.contains(currentIndex + 1)
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        let clamped = min(max(seconds, 0), duration)
        let time = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = clamped
        publishSystemNowPlaying()
    }

    func skipForward() {
        seek(to: currentTime + 15)
    }

    func skipBackward() {
        seek(to: currentTime - 15)
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func cyclePlaybackRate() {
        let current = playbackRate
        guard let index = availableRates.firstIndex(of: current) else {
            playbackRate = 1.0
            player?.rate = isPlaying ? playbackRate : 0
            return
        }

        let next = availableRates[(index + 1) % availableRates.count]
        playbackRate = next
        if isPlaying {
            player?.rate = next
        }
        publishSystemNowPlaying()
    }

    var playerURL: URL? {
        (player?.currentItem?.asset as? AVURLAsset)?.url
    }

    private func attachObservers(for item: AVPlayerItem) {
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.advanceToNextChapterIfAvailable()
            }
        }

        timeObserver = player?.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.2, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.currentTime = time.seconds.isFinite ? max(time.seconds, 0) : 0
                if self.isPlaying { self.saveProgress(force: false) }

                if let itemDuration = self.player?.currentItem?.duration.seconds,
                    itemDuration.isFinite,
                    itemDuration > 0
                {
                    self.duration = itemDuration
                    
                    if itemDuration - self.currentTime <= 5.0 {
                        self.preloadNextChapter()
                    }
                } else {
                    self.duration = 0
                }
            }
        }
    }
    
    private func preloadNextChapter() {
        guard let currentIndex, preloadedPlayerItem == nil else { return }
        let nextIndex = currentIndex + 1
        guard orderedURLs.indices.contains(nextIndex) else { return }
        let nextURL = orderedURLs[nextIndex]
        preloadedPlayerItem = AVPlayerItem(url: nextURL)
    }

    private func cleanupObservers() {
        if let timeObserver {
            player?.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }

        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
    }

    private func advanceToNextChapterIfAvailable() {
        guard let currentIndex else {
            isPlaying = false
            currentURL = nil
            return
        }

        let nextIndex = currentIndex + 1
        guard orderedURLs.indices.contains(nextIndex) else {
            if let nowPlaying { PlaybackProgressStore.clear(bookID: nowPlaying.bookID) }
            isPlaying = false
            currentURL = nil
            self.nowPlaying = nil
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        self.currentIndex = nextIndex
        play(url: orderedURLs[nextIndex])
    }

    // MARK: - Now playing

    private func updateNowPlaying(for url: URL) {
        let target = url.standardizedFileURL.path
        for book in DataStore.shared.audiobooks {
            if let chapter = book.chapters.first(where: { $0.audioFileURL?.standardizedFileURL.path == target }) {
                let title = chapter.title.trimmingCharacters(in: .whitespacesAndNewlines)
                nowPlaying = NowPlaying(
                    bookID: book.id,
                    chapterID: chapter.id,
                    bookTitle: book.title,
                    author: book.author,
                    chapterTitle: title.isEmpty ? "Chapter \(chapter.index + 1)" : title,
                    coverImageURL: book.coverImageURL,
                    coverColorHex: book.coverColor
                )
                return
            }
        }
        nowPlaying = nil
    }

    /// Persists the listening position (throttled unless `force`).
    private func saveProgress(force: Bool) {
        guard let nowPlaying, currentTime > 0 || force else { return }
        guard force || Date().timeIntervalSince(lastProgressSave) >= 5 else { return }
        lastProgressSave = Date()
        PlaybackProgressStore.save(bookID: nowPlaying.bookID, chapterID: nowPlaying.chapterID, seconds: currentTime)
    }

    private var artworkCache: (url: URL, artwork: MPMediaItemArtwork)?

    private func publishSystemNowPlaying() {
        guard let nowPlaying else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: nowPlaying.chapterTitle,
            MPMediaItemPropertyArtist: nowPlaying.author,
            MPMediaItemPropertyAlbumTitle: nowPlaying.bookTitle,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(playbackRate) : 0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(playbackRate),
        ]
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }

        if let coverURL = nowPlaying.coverImageURL {
            if artworkCache?.url != coverURL, let image = NSImage(contentsOf: coverURL) {
                artworkCache = (coverURL, MPMediaItemArtwork(boundsSize: image.size) { _ in image })
            }
            if let artwork = artworkCache?.artwork { info[MPMediaItemPropertyArtwork] = artwork }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }

    // MARK: - Media keys / Control Center

    private func registerRemoteCommands() {
        guard !remoteCommandsRegistered else { return }
        remoteCommandsRegistered = true
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.nextChapter() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previousChapter() }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skipForward() }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skipBackward() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
    }
}
