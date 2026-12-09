import SwiftUI

struct GenerationProgressView: View {
    let audiobookID: UUID
    let onClose: () -> Void

    @StateObject private var generationQueue = GenerationQueue.shared
    @StateObject private var dataStore = DataStore.shared
    @State private var cancellationRequested = false

    var body: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.md) {
            if let book = audiobook {
                header(book: book)
                chapterList(book: book)
                footer(book: book)
            } else {
                Text("Audiobook unavailable")
                    .font(AurisFonts.bodyBold)
                    .foregroundStyle(AurisColors.textPrimary)

                Button("Close") {
                    onClose()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(AurisSpacing.xl)
        .frame(minWidth: 760, minHeight: 520)
        .background(AurisColors.background)
        .interactiveDismissDisabled(isBlockingDismiss)
    }

    private var audiobook: Audiobook? {
        dataStore.audiobooks.first(where: { $0.id == audiobookID })
    }

    private var queueJobs: [GenerationJob] {
        generationQueue.queue.filter { $0.audiobookID == audiobookID }
    }

    private var isBlockingDismiss: Bool {
        generationQueue.isGenerating && !cancellationRequested
    }

    private func header(book: Audiobook) -> some View {
        VStack(alignment: .leading, spacing: AurisSpacing.xs) {
            Text("\(book.title) - Generating Audio")
                .font(AurisFonts.headingSerif)
                .tracking(AurisFonts.headingSerifTracking)
                .foregroundStyle(AurisColors.textPrimary)
                .lineLimit(2)

            Text("Batch generation in progress")
                .font(AurisFonts.caption)
                .foregroundStyle(AurisColors.textSecondary)
        }
    }

    private func chapterList(book: Audiobook) -> some View {
        ScrollView {
            LazyVStack(spacing: AurisSpacing.sm) {
                ForEach(chapterRows(for: book)) { row in
                    chapterRow(row, total: book.chapters.count)
                }
            }
            .padding(.vertical, AurisSpacing.xs)
        }
        .frame(maxWidth: .infinity)
        .background(AurisColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(AurisColors.border)
        }
    }

    private func footer(book: Audiobook) -> some View {
        VStack(alignment: .leading, spacing: AurisSpacing.md) {
            let completed = completedCount(in: book)
            let total = book.chapters.count
            let overallProgress = total == 0 ? 0 : Double(completed) / Double(total)

            VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                ProgressView(value: overallProgress)
                    .tint(AurisColors.accent)

                Text("\(completed) of \(total) chapters complete")
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.textSecondary)
            }

            HStack {
                if isAudiobookReady(book) {
                    Label("Audiobook ready", systemImage: "checkmark.circle.fill")
                        .font(AurisFonts.bodyBold)
                        .foregroundStyle(Color.green)

                    Spacer()

                    Button("Close") {
                        onClose()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AurisColors.accent)
                } else {
                    Spacer()

                    Button("Cancel") {
                        cancellationRequested = true
                        generationQueue.cancelAll()
                        onClose()
                    }
                    .buttonStyle(.bordered)
                    .disabled(!generationQueue.isGenerating)
                }
            }
        }
    }

    private func chapterRows(for book: Audiobook) -> [ChapterProgressRowData] {
        let chapterLookup = Dictionary(uniqueKeysWithValues: book.chapters.map { ($0.id, $0) })

        return book.chapters
            .sorted(by: { $0.index < $1.index })
            .map { chapter in
                let queueJob = queueJobs.first(where: { $0.chapterID == chapter.id })
                let status: ChapterGenerationStatus
                let progress: Double

                if let queueJob {
                    status = queueJob.status
                    progress = queueJob.progress
                } else {
                    status = chapter.generationStatus
                    progress = chapter.generationStatus == .completed ? 1 : 0
                }

                let generatingPosition = generatingChapterPosition(in: book, chapterLookup: chapterLookup)

                return ChapterProgressRowData(
                    chapterID: chapter.id,
                    chapterIndex: chapter.index,
                    chapterTitle: chapter.title,
                    status: status,
                    progress: progress,
                    generatingPosition: status == .generating ? generatingPosition : nil,
                    errorMessage: status == .failed ? queueJob?.errorMessage : nil
                )
            }
    }

    private func generatingChapterPosition(
        in book: Audiobook,
        chapterLookup: [UUID: Chapter]
    ) -> Int? {
        guard let generatingJob = queueJobs.first(where: { $0.status == .generating }) else {
            return nil
        }

        guard let chapter = chapterLookup[generatingJob.chapterID] else {
            return nil
        }

        return chapter.index + 1
    }

    private func chapterRow(_ row: ChapterProgressRowData, total: Int) -> some View {
        VStack(alignment: .leading, spacing: AurisSpacing.xs) {
            HStack(spacing: AurisSpacing.sm) {
                Text(row.displayTitle)
                    .font(AurisFonts.bodyBold)
                    .foregroundStyle(AurisColors.textPrimary)
                    .lineLimit(1)

                Spacer()

                Text(row.badgeText)
                    .font(AurisFonts.small)
                    .foregroundStyle(row.badgeForeground)
                    .padding(.horizontal, AurisSpacing.sm)
                    .padding(.vertical, 4)
                    .background(row.badgeBackground)
                    .clipShape(Capsule())
            }

            if row.status == .failed {
                HStack(alignment: .firstTextBaseline) {
                    Text(row.errorMessage ?? "Generation failed.")
                        .font(AurisFonts.small)
                        .foregroundStyle(AurisColors.destructive)
                        .lineLimit(3)
                    Spacer()
                    Button("Retry") { GenerationQueue.shared.retry(chapterID: row.chapterID) }
                        .controlSize(.small)
                }
            }

            if row.status == .generating {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: row.progress)
                        .tint(AurisColors.accent)

                    Text("Chapter \(row.generatingPosition ?? row.chapterIndex + 1) of \(total)")
                        .font(AurisFonts.small)
                        .foregroundStyle(AurisColors.textSecondary)
                }
            }
        }
        .padding(AurisSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AurisColors.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(AurisColors.border)
        }
    }

    private func completedCount(in book: Audiobook) -> Int {
        book.chapters.filter { $0.generationStatus == .completed && $0.audioFileURL != nil }.count
    }

    private func isAudiobookReady(_ book: Audiobook) -> Bool {
        !book.chapters.isEmpty && completedCount(in: book) == book.chapters.count
    }
}

private struct ChapterProgressRowData: Identifiable {
    let chapterID: UUID
    let chapterIndex: Int
    let chapterTitle: String
    let status: ChapterGenerationStatus
    let progress: Double
    let generatingPosition: Int?
    var errorMessage: String? = nil

    var id: UUID { chapterID }

    var displayTitle: String {
        chapterTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Chapter \(chapterIndex + 1)"
            : chapterTitle
    }

    var badgeText: String {
        switch status {
        case .pending:
            return "Pending"
        case .generating:
            return "Generating"
        case .completed:
            return "Done"
        case .failed:
            return "Failed"
        }
    }

    var badgeForeground: Color {
        switch status {
        case .pending:
            return AurisColors.textSecondary
        case .generating:
            return AurisColors.accent
        case .completed:
            return Color.green
        case .failed:
            return AurisColors.destructive
        }
    }

    var badgeBackground: Color {
        switch status {
        case .pending:
            return AurisColors.backgroundSecondary
        case .generating:
            return AurisColors.accent.opacity(0.12)
        case .completed:
            return Color.green.opacity(0.14)
        case .failed:
            return AurisColors.destructive.opacity(0.12)
        }
    }
}
