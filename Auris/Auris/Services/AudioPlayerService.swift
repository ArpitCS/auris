import AVFoundation
import Combine
import Foundation

@MainActor
final class AudioPlayerService: ObservableObject {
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
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        let clamped = min(max(seconds, 0), duration)
        let time = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = clamped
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
            player?.playImmediately(atRate: playbackRate)
            isPlaying = player != nil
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
            isPlaying = false
            currentURL = nil
            return
        }

        self.currentIndex = nextIndex
        play(url: orderedURLs[nextIndex])
    }
}
