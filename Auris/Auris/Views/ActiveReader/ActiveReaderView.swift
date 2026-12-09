import Combine
import SwiftUI
import UniformTypeIdentifiers

struct ActiveReaderView: View {
    let audiobook: Audiobook

    @EnvironmentObject var dataStore: DataStore
    @StateObject private var generationQueue = GenerationQueue.shared
    @ObservedObject private var audioPlayer = AudioPlayerService.shared

    @State private var selectedChapterID: UUID?
    @State private var activeChapterID: UUID?
    @State private var prefersLargeText = false
    @State private var followMode = false
    @State private var shuffleEnabled = false
    @State private var showGenerationProgressSheet = false
    @State private var bookToEdit: Audiobook?
    @State private var showChapterEditor = false
    @State private var bookToDelete: Audiobook?

    var body: some View {
        GeometryReader { proxy in
            let metrics = layoutMetrics(for: proxy.size.width)

            ZStack(alignment: .bottom) {
                HStack(spacing: metrics.columnSpacing) {
                    leftPanel
                        .frame(width: metrics.leftPanelWidth)

                    rightPanel(metrics: metrics)
                        .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, metrics.horizontalPadding)
                .padding(.top, metrics.topPadding)
                .padding(.bottom, metrics.playbackReservedHeight)

                playbackBar(width: metrics.playbackBarWidth)
                    .padding(.bottom, metrics.playbackBottomPadding)
            }
        }
        .background(AurisColors.background)
        .onAppear {
            if selectedChapterID == nil {
                selectedChapterID = currentAudiobook.chapters.first?.id
            }
            syncWithSharedPlayer()
            restorePlaybackPosition()
        }
        .onChange(of: currentAudiobook.chapters) { _, _ in
            reconfigureQueueIfOwned()
        }
        .onChange(of: audioPlayer.currentURL) { _, newValue in
            guard let newValue,
                let chapter = currentAudiobook.chapters.first(where: { $0.audioFileURL == newValue })
            else { return }

            activeChapterID = chapter.id
            selectedChapterID = chapter.id
        }
        .sheet(isPresented: $showGenerationProgressSheet) {
            GenerationProgressView(
                audiobookID: currentAudiobook.id,
                onClose: {
                    showGenerationProgressSheet = false
                }
            )
        }
        .sheet(isPresented: $showChapterEditor) {
            ChapterEditorView(audiobookID: currentAudiobook.id) { showChapterEditor = false }
                .environmentObject(dataStore)
        }
        .sheet(item: $bookToEdit) { book in
            EditBookView(book: book, onCancel: {
                bookToEdit = nil
            }, onSaved: { _ in
                bookToEdit = nil
            })
        }
        .alert("Delete Audiobook?", isPresented: Binding(get: { bookToDelete != nil }, set: { if !$0 { bookToDelete = nil } })) {
            Button("Cancel", role: .cancel) { bookToDelete = nil }
            Button("Delete", role: .destructive) {
                if let book = bookToDelete {
                    dataStore.deleteAudiobook(id: book.id)
                }
                bookToDelete = nil
            }
        } message: {
            if let title = bookToDelete?.title {
                Text("Are you sure you want to delete '\(title)' from your library? This action cannot be undone.")
            } else {
                Text("Are you sure you want to delete this audiobook?")
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Generate All Chapters") {
                        generateAllChapters()
                    }
                    Button("Edit Details") {
                        bookToEdit = currentAudiobook
                    }
                    Button("Edit Chapters...") {
                        showChapterEditor = true
                    }
                    Button("Export Audiobook...") {
                        exportAudiobook(currentAudiobook)
                    }
                    Divider()
                    Button("Delete from Library", role: .destructive) {
                        bookToDelete = currentAudiobook
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
    }

    private var currentAudiobook: Audiobook {
        dataStore.audiobooks.first(where: { $0.id == audiobook.id }) ?? audiobook
    }

    private var leftPanel: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.md) {
            VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                Text(currentAudiobook.title)
                    .font(AurisFonts.headingSerif)
                    .tracking(AurisFonts.headingSerifTracking)
                    .foregroundStyle(AurisColors.textPrimary)
                    .lineLimit(2)

                Text(authorMeta)
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.textTertiary)

                Button {
                    generateAllChapters()
                } label: {
                    Text("Generate All Chapters")
                        .font(AurisFonts.small)
                        .foregroundStyle(AurisColors.accent)
                        .padding(.horizontal, AurisSpacing.sm)
                        .padding(.vertical, 6)
                        .overlay {
                            Capsule()
                                .stroke(AurisColors.accent, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                        ForEach(currentAudiobook.chapters) { chapter in
                            chapterRow(chapter)
                                .id(chapter.id)
                        }
                    }
                    .padding(.vertical, AurisSpacing.md)
                    .padding(.horizontal, AurisSpacing.sm)
                }
            }
            .background(AurisColors.surface.opacity(0.7))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(AurisColors.border)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func chapterRow(_ chapter: Chapter) -> some View {
        let isPlayingChapter = chapter.id == activeChapterID
        let completed = chapter.generationStatus == .completed && chapter.audioFileURL != nil
        let queueJob = generationQueue.queue.first(where: { $0.chapterID == chapter.id })
        let queuedProgress = queueJob?.progress ?? 0
        let isGenerating = queueJob?.status == .generating
        let isQueued = queueJob?.status == .pending
        let isFailed = queueJob?.status == .failed || chapter.generationStatus == .failed
        let words = wordCount(chapter.rawText)

        return Button {
            selectedChapterID = chapter.id
            if completed, let audioURL = chapter.audioFileURL {
                activeChapterID = chapter.id
                configurePlaybackQueue(currentURL: audioURL)
                if isPlayingChapter {
                    audioPlayer.togglePlayPause()
                } else {
                    audioPlayer.play(url: audioURL)
                }
            }
        } label: {
            HStack(alignment: .center, spacing: AurisSpacing.sm + 4) {
                chapterGlyph(
                    isPlaying: isPlayingChapter, completed: completed, isGenerating: isGenerating,
                    isFailed: isFailed, progress: queuedProgress
                )

                VStack(alignment: .leading, spacing: 5) {
                    Text(chapterDisplayTitle(chapter))
                        .font(AurisFonts.headingSerif)
                        .tracking(AurisFonts.headingSerifTracking)
                        .foregroundStyle(AurisColors.textPrimary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)

                    if isPlayingChapter {
                        playbackProgressRow
                        Text("\(formatMMSS(audioPlayer.currentTime)) / \(formatMMSS(audioPlayer.duration))")
                            .font(AurisFonts.small)
                            .monospacedDigit()
                            .foregroundStyle(AurisColors.accent)
                    } else if isGenerating {
                        playbackBar(fraction: queuedProgress)
                        Text("Generating \u{2022} \(Int(queuedProgress * 100))%")
                            .font(AurisFonts.small)
                            .foregroundStyle(AurisColors.textSecondary)
                    } else if completed {
                        Text("\(formatMMSS(chapter.durationSeconds ?? 0)) \u{2022} \(words.formatted()) words")
                            .font(AurisFonts.small)
                            .monospacedDigit()
                            .foregroundStyle(AurisColors.textSecondary)
                    } else if isFailed {
                        Text("Generation failed")
                            .font(AurisFonts.small)
                            .foregroundStyle(AurisColors.destructive)
                    } else {
                        Text("\(words.formatted()) words \u{2022} \(isQueued ? "Queued" : "Text only")")
                            .font(AurisFonts.small)
                            .foregroundStyle(AurisColors.textSecondary)
                    }
                }

                Spacer(minLength: 0)

                if !completed && !isGenerating && !isQueued {
                    Button(isFailed ? "Retry" : "Generate") {
                        enqueueChapter(chapter)
                    }
                    .buttonStyle(.plain)
                    .font(AurisFonts.small)
                    .foregroundStyle(AurisColors.accent)
                    .padding(.horizontal, AurisSpacing.sm + 2)
                    .padding(.vertical, 5)
                    .overlay { Capsule().stroke(AurisColors.accent.opacity(0.7), lineWidth: 1) }
                }
            }
            .padding(.horizontal, AurisSpacing.sm + 4)
            .padding(.vertical, AurisSpacing.sm + 2)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isPlayingChapter ? AurisColors.accent.opacity(0.10) : AurisColors.surface.opacity(completed ? 0.9 : 0.4))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isPlayingChapter ? AurisColors.accent.opacity(0.55) : AurisColors.border, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(chapterDisplayTitle(chapter))
    }

    @ViewBuilder
    private func chapterGlyph(isPlaying: Bool, completed: Bool, isGenerating: Bool, isFailed: Bool, progress: Double) -> some View {
        ZStack {
            if isGenerating {
                Circle().stroke(AurisColors.borderStrong, lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: max(progress, 0.04))
                    .stroke(AurisColors.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            } else {
                Circle().fill(isPlaying ? AurisColors.accent : (completed ? AurisColors.accent.opacity(0.14) : AurisColors.backgroundSecondary))
                Image(systemName: isFailed ? "exclamationmark" : (isPlaying && audioPlayer.isPlaying ? "pause.fill" : (completed ? "play.fill" : "text.alignleft")))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isPlaying ? Color.white : (isFailed ? AurisColors.destructive : (completed ? AurisColors.accent : AurisColors.textSecondary)))
            }
        }
        .frame(width: 32, height: 32)
    }

    private func playbackBar(fraction: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(AurisColors.borderStrong)
                Capsule().fill(AurisColors.accent).frame(width: proxy.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 4)
    }

    private var playbackProgressRow: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(AurisColors.borderStrong)
                    .frame(height: 4)

                RoundedRectangle(cornerRadius: 2)
                    .fill(AurisColors.accent)
                    .frame(width: proxy.size.width * chapterProgress, height: 4)
            }
        }
        .frame(height: 4)
    }

    private func rightPanel(metrics: LayoutMetrics) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 10)
                .fill(AurisColors.surface.opacity(0.78))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(AurisColors.border)
                }

            if playableChapterURLs.isEmpty {
                VStack(spacing: AurisSpacing.md) {
                    Image(systemName: "waveform.slash")
                        .font(.system(size: 48))
                        .foregroundStyle(AurisColors.textSecondary)
                        .accessibilityHidden(true)
                    Text("No chapters generated yet")
                        .font(AurisFonts.headingSerif)
                        .foregroundStyle(AurisColors.textPrimary)
                    Text("Select a voice profile and generate the audio to listen or read along.")
                        .font(AurisFonts.caption)
                        .foregroundStyle(AurisColors.textSecondary)
                        .multilineTextAlignment(.center)
                    Button("Generate Audio") {
                        generateAllChapters()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AurisColors.accent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                            if let chapter = selectedChapter {
                                // Skip the eyebrow when the heading already says "Chapter …".
                                if !chapterDisplayTitle(chapter).lowercased().hasPrefix("chapter") {
                                    Text("CHAPTER \(chapter.index + 1)")
                                        .font(AurisFonts.caption)
                                        .tracking(2.5)
                                        .foregroundStyle(AurisColors.accent)
                                        .textCase(.uppercase)
                                }
                                Color.clear.frame(height: 0).id(chapter.id)

                                Text(chapterDisplayTitle(chapter))
                                    .font(readerHeadingFont(metrics: metrics))
                                    .foregroundStyle(AurisColors.textPrimary)

                                LazyVStack(alignment: .leading, spacing: readerLineSpacing(metrics: metrics) * 2.1) {
                                    let paragraphs = chapter.rawText.components(separatedBy: "\n\n")
                                    ForEach(Array(paragraphs.enumerated()), id: \.offset) { index, paragraph in
                                        Text(paragraph)
                                            .font(readerBodyFont(metrics: metrics))
                                            .lineSpacing(readerLineSpacing(metrics: metrics))
                                            .foregroundStyle(AurisColors.textPrimary)
                                            .textSelection(.enabled)
                                    }
                                }
                            } else {
                                Text("No chapter selected")
                                    .font(AurisFonts.headingSerif)
                                    .foregroundStyle(AurisColors.textSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, metrics.readerHorizontalInset)
                        .padding(.top, metrics.readerTopInset)
                        .padding(.bottom, 180)
                    }
                    .onChange(of: activeChapterID) { _, newValue in
                        guard let newValue else { return }
                        withAnimation(.easeInOut(duration: 0.25)) {
                            reader.scrollTo(newValue, anchor: .top)
                        }
                    }
                }
            }

            HStack(spacing: AurisSpacing.sm) {
                Button {
                    prefersLargeText.toggle()
                } label: {
                    Image(systemName: prefersLargeText ? "textformat.size.larger" : "textformat")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AurisColors.textSecondary)
                .background(AurisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
                .accessibilityLabel("Toggle large text")

                Button {
                    followMode.toggle()
                } label: {
                    Image(systemName: followMode ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AurisColors.textSecondary)
                .background(AurisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
                .accessibilityLabel("Toggle follow mode")
            }
            .padding(AurisSpacing.md)
        }
    }

    private func playbackBar(width: CGFloat) -> some View {
        VStack(spacing: AurisSpacing.md) {
            ZStack {
                HStack(spacing: 6) {
                    ForEach(0..<32, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(AurisColors.border.opacity(0.55))
                            .frame(width: 8, height: CGFloat(12 + (index % 7) * 3))
                    }
                }
                .frame(maxWidth: .infinity)
                .opacity(0.35)

                VStack(spacing: AurisSpacing.xs) {
                    Slider(
                        value: Binding(
                            get: { audioPlayer.currentTime },
                            set: { audioPlayer.seek(to: $0) }
                        ),
                        in: 0...max(audioPlayer.duration, 0.01)
                    )
                    .tint(AurisColors.accent)

                    HStack {
                        Text(formatMMSS(audioPlayer.currentTime))
                        Spacer()
                        Text("-\(formatMMSS(max(audioPlayer.duration - audioPlayer.currentTime, 0)))")
                    }
                    .font(AurisFonts.small)
                    .foregroundStyle(AurisColors.textSecondary)
                }
                .padding(.horizontal, AurisSpacing.lg)
            }

            HStack(spacing: AurisSpacing.md) {
                controlButton(symbol: shuffleEnabled ? "shuffle.circle.fill" : "shuffle") {
                    shuffleEnabled.toggle()
                }
                .accessibilityLabel("Toggle shuffle")

                controlButton(symbol: "backward.end.fill") {
                    jumpChapter(step: -1)
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .accessibilityLabel("Previous chapter")

                Button {
                    audioPlayer.togglePlayPause()
                } label: {
                    Image(systemName: audioPlayer.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(AurisColors.surface)
                        .frame(width: 56, height: 56)
                        .background(AurisColors.accent)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.space, modifiers: [])
                .accessibilityLabel(audioPlayer.isPlaying ? "Pause" : "Play")

                controlButton(symbol: "forward.end.fill") {
                    jumpChapter(step: 1)
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .accessibilityLabel("Next chapter")

                Button {
                    audioPlayer.cyclePlaybackRate()
                } label: {
                    Text("\(String(format: "%.2gx", audioPlayer.playbackRate))")
                        .font(AurisFonts.caption)
                        .foregroundStyle(AurisColors.textPrimary)
                        .frame(width: 54, height: 34)
                        .background(AurisColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
                        .overlay {
                            RoundedRectangle(cornerRadius: AurisRadius.button)
                                .stroke(AurisColors.border)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cycle playback rate")
            }
        }
        .frame(width: width, height: 126)
        .padding(.horizontal, AurisSpacing.md)
        .padding(.vertical, AurisSpacing.sm)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(AurisColors.border)
        }
        .aurisShadow(AurisShadows.floatingShadow)
    }

    private func controlButton(symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(AurisColors.textPrimary)
                .frame(width: 34, height: 34)
                .background(AurisColors.surface)
                .clipShape(Circle())
                .overlay {
                    Circle().stroke(AurisColors.border)
                }
        }
        .buttonStyle(.plain)
    }

    private var selectedChapter: Chapter? {
        if let selectedChapterID,
            let chapter = currentAudiobook.chapters.first(where: { $0.id == selectedChapterID })
        {
            return chapter
        }
        return currentAudiobook.chapters.first
    }

    private var playableChapterURLs: [URL] {
        currentAudiobook.chapters
            .compactMap { chapter in
                guard chapter.generationStatus == .completed else { return nil }
                return chapter.audioFileURL
            }
    }

    private var currentPlayingURL: URL? {
        if let activeChapterID,
            let active = currentAudiobook.chapters.first(where: { $0.id == activeChapterID })
        {
            return active.audioFileURL
        }
        return nil
    }

    private var chapterProgress: CGFloat {
        guard audioPlayer.duration > 0 else { return 0 }
        return CGFloat(min(max(audioPlayer.currentTime / audioPlayer.duration, 0), 1))
    }

    private func readerBodyFont(metrics: LayoutMetrics) -> Font {
        let size: CGFloat = prefersLargeText ? metrics.readerBodyLargeSize : metrics.readerBodySize
        return AurisFonts.serif(size: size)
    }

    private func readerHeadingFont(metrics: LayoutMetrics) -> Font {
        AurisFonts.serif(size: metrics.readerHeadingSize)
    }

    private func readerLineSpacing(metrics: LayoutMetrics) -> CGFloat {
        prefersLargeText ? metrics.readerBodyLargeLineSpacing : metrics.readerBodyLineSpacing
    }

    private var authorMeta: String {
        currentAudiobook.author
    }

    private func chapterDisplayTitle(_ chapter: Chapter) -> String {
        chapter.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Chapter \(chapter.index + 1)"
            : chapter.title
    }

    private func enqueueChapter(_ chapter: Chapter) {
        generationQueue.enqueueChapters([chapter], of: currentAudiobook, voiceID: voiceID(for: currentAudiobook))
    }

    private func generateAllChapters() {
        let chaptersToGenerate = currentAudiobook.chapters.filter {
            !($0.generationStatus == .completed && $0.audioFileURL != nil)
        }

        if !chaptersToGenerate.isEmpty {
            generationQueue.enqueueChapters(
                chaptersToGenerate,
                of: currentAudiobook,
                voiceID: voiceID(for: currentAudiobook)
            )
        }

        showGenerationProgressSheet = true
    }

    private func exportAudiobook(_ book: Audiobook) {
        ExportService.shared.presentExportPanel(for: book)
    }

    private func voiceID(for audiobook: Audiobook) -> String {
        audiobook.voiceID ?? dataStore.settings.voiceID
    }

    /// Re-opens the chapter the listener left off in, paused at the saved position.
    private func restorePlaybackPosition() {
        guard audioPlayer.playerURL == nil,
            let saved = PlaybackProgressStore.load(bookID: currentAudiobook.id),
            let chapter = currentAudiobook.chapters.first(where: { $0.id == saved.chapterID }),
            chapter.generationStatus == .completed,
            let url = chapter.audioFileURL,
            FileManager.default.fileExists(atPath: url.path)
        else { return }

        // Rewind a few seconds so listening resumes with context; ignore positions at the very end.
        var start = max(saved.seconds - 3, 0)
        if let duration = chapter.durationSeconds, start >= duration - 2 { start = 0 }

        selectedChapterID = chapter.id
        activeChapterID = chapter.id
        configurePlaybackQueue(currentURL: url)
        audioPlayer.play(url: url, startAt: start, autoplay: false)
    }

    /// If the shared player is already playing a chapter of this book (e.g. started from the mini
    /// player), reflect it in the reader instead of resetting the queue.
    private func syncWithSharedPlayer() {
        guard let nowPlaying = audioPlayer.nowPlaying, nowPlaying.bookID == currentAudiobook.id else {
            reconfigureQueueIfOwned()
            return
        }
        activeChapterID = nowPlaying.chapterID
        selectedChapterID = nowPlaying.chapterID
        configurePlaybackQueue(currentURL: audioPlayer.playerURL)
    }

    /// Rebuilds the queue unless the shared player is busy with a different book.
    private func reconfigureQueueIfOwned() {
        if let nowPlaying = audioPlayer.nowPlaying, nowPlaying.bookID != currentAudiobook.id { return }
        configurePlaybackQueue(currentURL: currentPlayingURL)
    }

    private func configurePlaybackQueue(currentURL: URL?) {
        let urls = playableChapterURLs
        audioPlayer.setQueue(urls: urls, currentURL: currentURL)
    }

    private func jumpChapter(step: Int) {
        guard let currentURL = audioPlayer.playerURL,
            let currentIndex = playableChapterURLs.firstIndex(of: currentURL)
        else {
            if let firstURL = playableChapterURLs.first {
                if let chapter = currentAudiobook.chapters.first(where: { $0.audioFileURL == firstURL }) {
                    selectedChapterID = chapter.id
                    activeChapterID = chapter.id
                }
                audioPlayer.setQueue(urls: playableChapterURLs, currentURL: firstURL)
                audioPlayer.play(url: firstURL)
            }
            return
        }

        let nextIndex = min(max(currentIndex + step, 0), playableChapterURLs.count - 1)
        guard playableChapterURLs.indices.contains(nextIndex) else { return }

        let nextURL = playableChapterURLs[nextIndex]
        if let chapter = currentAudiobook.chapters.first(where: { $0.audioFileURL == nextURL }) {
            selectedChapterID = chapter.id
            activeChapterID = chapter.id
        }
        audioPlayer.setQueue(urls: playableChapterURLs, currentURL: nextURL)
        audioPlayer.play(url: nextURL)
    }
    private func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    private func formatMMSS(_ value: Double) -> String {
        let total = max(Int(value.rounded()), 0)
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func layoutMetrics(for width: CGFloat) -> LayoutMetrics {
        let compact = width < 920
        let horizontalPadding: CGFloat = compact ? 16 : 32
        let topPadding: CGFloat = compact ? 16 : 32
        let columnSpacing: CGFloat = compact ? 16 : 32

        let maxLeft: CGFloat = compact ? 250 : 320
        let minLeft: CGFloat = compact ? 205 : 260
        var leftPanelWidth = min(maxLeft, max(minLeft, width * 0.30))

        let minimumRight: CGFloat = compact ? 420 : 560
        let occupied = horizontalPadding * 2 + columnSpacing + leftPanelWidth + minimumRight
        if occupied > width {
            leftPanelWidth = max(minLeft, width - (horizontalPadding * 2 + columnSpacing + minimumRight))
        }

        let playbackBarWidth = min(566, max(420, width - (horizontalPadding * 2 + 24)))

        return LayoutMetrics(
            horizontalPadding: horizontalPadding,
            topPadding: topPadding,
            columnSpacing: columnSpacing,
            leftPanelWidth: leftPanelWidth,
            playbackReservedHeight: 196,
            playbackBottomPadding: 24,
            playbackBarWidth: playbackBarWidth,
            readerHorizontalInset: compact ? 40 : 68,
            readerTopInset: compact ? 52 : 72,
            readerHeadingSize: compact ? 38 : 48,
            readerBodySize: compact ? 17 : 18,
            readerBodyLargeSize: compact ? 20 : 21,
            readerBodyLineSpacing: compact ? 16 : 18,
            readerBodyLargeLineSpacing: compact ? 22 : 24
        )
    }
}

private struct LayoutMetrics {
    let horizontalPadding: CGFloat
    let topPadding: CGFloat
    let columnSpacing: CGFloat
    let leftPanelWidth: CGFloat
    let playbackReservedHeight: CGFloat
    let playbackBottomPadding: CGFloat
    let playbackBarWidth: CGFloat
    let readerHorizontalInset: CGFloat
    let readerTopInset: CGFloat
    let readerHeadingSize: CGFloat
    let readerBodySize: CGFloat
    let readerBodyLargeSize: CGFloat
    let readerBodyLineSpacing: CGFloat
    let readerBodyLargeLineSpacing: CGFloat
}
