import SwiftUI

/// Single-row "now playing" bar shown on every page while a chapter is loaded
/// (hidden on the full reader of the same book, which has its own larger controls).
struct MiniPlayerView: View {
    let hiddenForBookID: UUID?
    let onOpenBook: (UUID) -> Void

    @ObservedObject private var player = AudioPlayerService.shared
    @State private var isScrubbing = false
    @State private var scrubFraction: Double = 0

    var body: some View {
        if let nowPlaying = player.nowPlaying, nowPlaying.bookID != hiddenForBookID {
            HStack(spacing: AurisSpacing.md) {
                transport
                nowPlayingInfo(nowPlaying)
                trailing(nowPlaying)
            }
            .padding(.horizontal, AurisSpacing.lg + 6)
            .frame(height: 64)
            .frame(maxWidth: 820)
            .background(.ultraThinMaterial.opacity(0.85))
            .background(AurisColors.surface.opacity(0.25))
            .clipShape(Capsule())
            .overlay { Capsule().stroke(AurisColors.border) }
            .aurisShadow(AurisShadows.floatingShadow)
            .padding(.horizontal, AurisSpacing.lg)
            .padding(.vertical, AurisSpacing.md)
            .frame(maxWidth: .infinity)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .animation(.easeOut(duration: 0.2), value: player.nowPlaying?.bookID)
        }
    }

    // MARK: - Pieces

    private var transport: some View {
        HStack(spacing: AurisSpacing.md) {
            iconButton("backward.fill", label: "Previous chapter") { player.previousChapter() }

            Button { player.togglePlayPause() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(AurisColors.textPrimary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

            iconButton("forward.fill", label: "Next chapter") { player.nextChapter() }
                .opacity(player.hasNextChapter ? 1 : 0.35)
                .disabled(!player.hasNextChapter)
        }
    }

    private func nowPlayingInfo(_ info: NowPlaying) -> some View {
        HStack(spacing: AurisSpacing.sm + 2) {
            VStack(alignment: .leading, spacing: 3) {
                Text(info.chapterTitle)
                    .font(AurisFonts.bodyBold)
                    .foregroundStyle(AurisColors.textPrimary)
                    .lineLimit(1)
                Text("\(info.bookTitle) \u{2014} \(info.author)")
                    .font(AurisFonts.small)
                    .foregroundStyle(AurisColors.textSecondary)
                    .lineLimit(1)

                progressBar
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { onOpenBook(info.bookID) }
        .help("Open in reader")
    }

    private var progressBar: some View {
        let fraction = isScrubbing ? scrubFraction : (player.duration > 0 ? player.currentTime / player.duration : 0)
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(AurisColors.borderStrong)
                Capsule().fill(AurisColors.accent).frame(width: proxy.size.width * min(max(fraction, 0), 1))
            }
            .frame(height: 4)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isScrubbing = true
                        scrubFraction = min(max(value.location.x / max(proxy.size.width, 1), 0), 1)
                    }
                    .onEnded { value in
                        let target = min(max(value.location.x / max(proxy.size.width, 1), 0), 1)
                        player.seek(to: target * player.duration)
                        isScrubbing = false
                    }
            )
        }
        .frame(height: 12)
    }

    private func trailing(_ info: NowPlaying) -> some View {
        HStack(spacing: AurisSpacing.md) {
            Text("-\(format(max(player.duration - player.currentTime, 0)))")
                .font(AurisFonts.small)
                .monospacedDigit()
                .foregroundStyle(AurisColors.textSecondary)

            Button { player.cyclePlaybackRate() } label: {
                Text(String(format: "%.2gx", player.playbackRate))
                    .font(AurisFonts.small)
                    .foregroundStyle(AurisColors.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .overlay { Capsule().stroke(AurisColors.borderStrong) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Playback speed")

            iconButton("book.pages", label: "Open in reader") { onOpenBook(info.bookID) }
        }
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AurisColors.textPrimary.opacity(0.85))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func format(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
