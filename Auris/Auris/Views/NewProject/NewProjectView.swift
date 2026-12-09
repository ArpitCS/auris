import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct NewProjectView: View {
    @EnvironmentObject var dataStore: DataStore

    let onCancel: () -> Void
    let onCreated: (Audiobook) -> Void

    @State private var titleText = ""
    @State private var authorText = ""
    @State private var selectedBinding = BindingColor.oxblood
    @State private var selectedFileURL: URL?
    @State private var isCreating = false

    init(onCancel: @escaping () -> Void = {}, onCreated: @escaping (Audiobook) -> Void = { _ in }) {
        self.onCancel = onCancel
        self.onCreated = onCreated
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let horizontalPadding = horizontalPadding(for: width)
            let columnGap = columnGap(for: width)
            let panelWidth = panelWidth(
                for: width,
                horizontalPadding: horizontalPadding,
                gap: columnGap
            )

            HStack(spacing: columnGap) {
                leftPanel
                    .frame(width: panelWidth)

                rightPanel
                    .frame(width: panelWidth)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, AurisSpacing.lg)
        }
        .background(AurisColors.background)
    }

    private func panelWidth(for totalWidth: CGFloat, horizontalPadding: CGFloat, gap: CGFloat) -> CGFloat {
        let available = max(totalWidth - (horizontalPadding * 2) - gap, 0)
        let ideal = available / 2
        return min(max(ideal, 300), 352)
    }

    private func columnGap(for width: CGFloat) -> CGFloat {
        if width < 860 { return 24 }
        if width < 980 { return 32 }
        return 96
    }

    private func horizontalPadding(for width: CGFloat) -> CGFloat {
        if width < 860 { return AurisSpacing.md }
        if width < 980 { return AurisSpacing.lg }
        return AurisSpacing.xl
    }

    private var leftPanel: some View {
        VStack {
            BookCoverPreview(
                title: titleText,
                author: authorText,
                bindingColor: selectedBinding.color
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var rightPanel: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.lg) {
            VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                Text("New Folio")
                    .font(AurisFonts.displayTitle)
                    .tracking(AurisFonts.displayTitleTracking)
                    .foregroundStyle(AurisColors.textPrimary)

                Text("Prepare the binding for your next manuscript.")
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.textSecondary)
            }

            labeledInput(
                label: "Title of the Work",
                text: $titleText,
                placeholder: "Enter a title"
            )

            labeledInput(
                label: "Author Name",
                text: $authorText,
                placeholder: "Enter author name"
            )

            VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                Text("Binding Color")
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.textSecondary)

                HStack(spacing: 16) {
                    ForEach(BindingColor.allCases, id: \.self) { swatch in
                        Button {
                            selectedBinding = swatch
                        } label: {
                            Circle()
                                .fill(swatch.color)
                                .frame(width: 32, height: 32)
                                .overlay {
                                    if swatch == selectedBinding {
                                        Circle()
                                            .stroke(swatch.color, lineWidth: 2)
                                            .padding(-5)
                                            .shadow(
                                                color: swatch.color.opacity(0.35),
                                                radius: 6,
                                                x: 0,
                                                y: 2
                                            )
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                Button {
                    openManuscriptPicker()
                } label: {
                    HStack(spacing: AurisSpacing.sm) {
                        Image(systemName: "doc")
                        Text("Choose Manuscript...")
                            .font(AurisFonts.body)
                    }
                    .foregroundStyle(AurisColors.textPrimary)
                    .padding(.horizontal, AurisSpacing.md)
                    .frame(height: 44)
                    .frame(maxWidth: .infinity)
                    .background(AurisColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
                    .overlay {
                        RoundedRectangle(cornerRadius: AurisRadius.button)
                            .stroke(AurisColors.border)
                    }
                }
                .buttonStyle(.plain)

                if let fileName = selectedFileURL?.lastPathComponent {
                    Text(fileName)
                        .font(AurisFonts.caption)
                        .foregroundStyle(AurisColors.textTertiary)
                        .lineLimit(1)
                }
            }

            Spacer()

            HStack(spacing: AurisSpacing.sm) {
                Button("Cancel") {
                    onCancel()
                }
                .buttonStyle(.plain)
                .font(AurisFonts.body)
                .foregroundStyle(AurisColors.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(AurisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
                .overlay {
                    RoundedRectangle(cornerRadius: AurisRadius.button)
                        .stroke(AurisColors.border)
                }

                Button {
                    createFolio()
                } label: {
                    Group {
                        if isCreating {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(AurisColors.surface)
                        } else {
                            Text("Create Folio")
                                .font(AurisFonts.body)
                        }
                    }
                    .foregroundStyle(AurisColors.surface)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(AurisColors.accent)
                    .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
                }
                .buttonStyle(.plain)
                .disabled(isCreating)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func labeledInput(label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: AurisSpacing.sm) {
            Text(label)
                .font(AurisFonts.caption)
                .foregroundStyle(AurisColors.textSecondary)

            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(AurisFonts.body)
                .foregroundStyle(AurisColors.textPrimary)
                .padding(.horizontal, AurisSpacing.md)
                .frame(height: 44)
                .background(AurisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
                .overlay {
                    RoundedRectangle(cornerRadius: AurisRadius.button)
                        .stroke(AurisColors.border)
                }
        }
    }

    private func openManuscriptPicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.allowedContentTypes = supportedTypes
        panel.prompt = "Choose"

        if panel.runModal() == .OK, let url = panel.url {
            selectedFileURL = url
            prefillMetadata(from: url)
        }
    }

    /// Fills in the title and author from the file when those fields are still empty.
    private func prefillMetadata(from url: URL) {
        Task {
            let metadata = await Task.detached { BookImporter().metadata(from: url) }.value
            if titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let title = metadata.title {
                titleText = title
            }
            if authorText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let author = metadata.author {
                authorText = author
            }
        }
    }

    private var supportedTypes: [UTType] {
        var types: [UTType] = [.plainText, .pdf]
        if let epub = UTType(filenameExtension: "epub") {
            types.append(epub)
        }
        return types
    }

    private func createFolio() {
        let trimmedTitle = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            ToastManager.shared.showToast(message: "Please enter a title before creating the folio.", style: .error)
            return
        }

        guard let manuscriptURL = selectedFileURL else {
            ToastManager.shared.showToast(message: "Please choose a manuscript file (.txt, .epub, or .pdf).", style: .error)
            return
        }

        isCreating = true

        Task {
            do {
                // Parsing and chapter detection can take a moment for long books; keep them off the main thread.
                var chapters = try await Task.detached { () -> [Chapter] in
                    let imported = try BookImporter().importBook(from: manuscriptURL)
                    let splitter = ChapterSplitter()
                    if let importedChapters = imported.chapters {
                        return splitter.chapters(from: importedChapters)
                    }
                    return splitter.splitIntoChapters(text: imported.text, title: trimmedTitle)
                }.value

                let bookID = UUID()
                let now = Date()
                let safeAuthor = authorText.trimmingCharacters(in: .whitespacesAndNewlines)

                chapters = chapters.enumerated().map { index, chapter in
                    Chapter(
                        id: chapter.id,
                        audiobookID: bookID,
                        index: index,
                        title: chapter.title,
                        rawText: chapter.rawText,
                        audioFileURL: chapter.audioFileURL,
                        durationSeconds: chapter.durationSeconds,
                        generationStatus: chapter.generationStatus,
                        generatedAt: chapter.generatedAt
                    )
                }

                let book = Audiobook(
                    id: bookID,
                    title: trimmedTitle,
                    author: safeAuthor.isEmpty ? "Unknown Author" : safeAuthor,
                    coverColor: selectedBinding.hex,
                    coverImageURL: nil,
                    sourceFileURL: manuscriptURL,
                    chapters: chapters,
                    voiceID: nil,
                    createdAt: now,
                    lastOpenedAt: nil
                )

                dataStore.addAudiobook(book)
                onCreated(book)
            } catch {
                ToastManager.shared.showToast(message: error.localizedDescription, style: .error)
            }

            isCreating = false
        }
    }
}

private enum BindingColor: CaseIterable {
    case oxblood
    case navy
    case forestGreen
    case burntOrange
    case royalBlue

    var hex: String {
        switch self {
        case .oxblood:
            return "#6B1E1E"
        case .navy:
            return "#1B2A4A"
        case .forestGreen:
            return "#1E3B2F"
        case .burntOrange:
            return "#8B3A1C"
        case .royalBlue:
            return "#1A3A6B"
        }
    }

    var color: Color { Color(hex: hex) }
}

private struct BookCoverPreview: View {
    let title: String
    let author: String
    let bindingColor: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: AurisRadius.card)
                .fill(bindingColor)

            LeatherTextureOverlay()
                .clipShape(RoundedRectangle(cornerRadius: AurisRadius.card))

            VStack(spacing: AurisSpacing.md) {
                Spacer()

                Text(displayTitle)
                    .font(AurisFonts.headingSerifItalic)
                    .tracking(AurisFonts.headingSerifItalicTracking)
                    .foregroundStyle(Color.white.opacity(0.92))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, AurisSpacing.lg)

                Rectangle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 120, height: 1)

                Text(displayAuthor)
                    .font(AurisFonts.caption)
                    .foregroundStyle(Color.white.opacity(0.86))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, AurisSpacing.lg)

                Spacer()
            }
        }
        .frame(width: 256, height: 384)
        .aurisShadow(AurisShadows.floatingShadow)
    }

    private var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled Manuscript" : trimmed
    }

    private var displayAuthor: String {
        let trimmed = author.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Author Name" : trimmed
    }
}

private struct LeatherTextureOverlay: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.white.opacity(0.07), Color.black.opacity(0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, size in
                for index in 0..<220 {
                    let x = seededFraction(index * 37 + 11) * size.width
                    let y = seededFraction(index * 91 + 7) * size.height
                    let radius = 0.55 + seededFraction(index * 53 + 3) * 1.2
                    let alpha = 0.035 + seededFraction(index * 17 + 5) * 0.03

                    context.fill(
                        Path(ellipseIn: CGRect(x: x, y: y, width: radius, height: radius)),
                        with: .color(Color.white.opacity(alpha))
                    )
                }
            }
        }
        .blendMode(.overlay)
        .allowsHitTesting(false)
    }

    private func seededFraction(_ seed: Int) -> CGFloat {
        let value = (seed &* 1103515245 &+ 12345) & 0x7fffffff
        return CGFloat(value % 1000) / 1000.0
    }
}
