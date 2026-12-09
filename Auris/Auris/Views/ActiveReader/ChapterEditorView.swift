import SwiftUI

/// Rename, delete, merge and split chapters. Edits that change a chapter's text discard its audio.
struct ChapterEditorView: View {
    let audiobookID: UUID
    let onClose: () -> Void

    @EnvironmentObject private var dataStore: DataStore
    @State private var splitTarget: Chapter?

    private var book: Audiobook? { dataStore.audiobooks.first { $0.id == audiobookID } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Edit Chapters").font(.headline)
                Spacer()
                Button("Done", action: onClose).keyboardShortcut(.defaultAction)
            }
            .padding()
            Divider()

            if let book {
                List {
                    ForEach(book.chapters) { chapter in
                        row(chapter, isLast: chapter.id == book.chapters.last?.id)
                    }
                }
            }
        }
        .frame(width: 620, height: 560)
        .sheet(item: $splitTarget) { chapter in
            SplitChapterView(chapter: chapter) { paragraph in
                apply(ChapterEditing.split(chapter.id, atParagraph: paragraph, in: book?.chapters ?? []))
                splitTarget = nil
            } onCancel: {
                splitTarget = nil
            }
        }
    }

    private func row(_ chapter: Chapter, isLast: Bool) -> some View {
        HStack {
            Text("\(chapter.index + 1)").foregroundStyle(.secondary).frame(width: 28, alignment: .trailing)
            TextField("Title", text: Binding(
                get: { chapter.title },
                set: { apply(ChapterEditing.rename(chapter.id, to: $0, in: book?.chapters ?? [])) }
            ))
            .textFieldStyle(.plain)
            Text("\(chapter.rawText.split { $0.isWhitespace }.count) words")
                .font(.caption).foregroundStyle(.secondary)
            Menu {
                Button("Split…") { splitTarget = chapter }
                    .disabled(ChapterEditing.paragraphs(of: chapter.rawText).count < 2)
                Button("Merge with Next") {
                    apply(ChapterEditing.mergeWithNext(chapter.id, in: book?.chapters ?? []))
                }
                .disabled(isLast)
                Divider()
                Button("Delete", role: .destructive) {
                    apply(ChapterEditing.delete(chapter.id, from: book?.chapters ?? []))
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private func apply(_ result: ChapterEditing.Result) {
        guard let book else { return }
        for url in result.staleAudio { try? FileManager.default.removeItem(at: url) }
        dataStore.updateAudiobook(Audiobook(
            id: book.id, title: book.title, author: book.author, coverColor: book.coverColor,
            coverImageURL: book.coverImageURL, sourceFileURL: book.sourceFileURL,
            chapters: result.chapters, voiceID: book.voiceID,
            createdAt: book.createdAt, lastOpenedAt: book.lastOpenedAt
        ))
    }
}

private struct SplitChapterView: View {
    let chapter: Chapter
    let onSplit: (Int) -> Void
    let onCancel: () -> Void

    var body: some View {
        let paragraphs = ChapterEditing.paragraphs(of: chapter.rawText)
        VStack(spacing: 0) {
            HStack {
                Text("Start a new chapter at…").font(.headline)
                Spacer()
                Button("Cancel", action: onCancel)
            }
            .padding()
            Divider()
            List(Array(paragraphs.enumerated()).dropFirst(), id: \.offset) { index, paragraph in
                Button { onSplit(index) } label: {
                    Text(paragraph).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 560, height: 480)
    }
}
