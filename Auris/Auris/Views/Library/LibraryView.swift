import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject var dataStore: DataStore
    @StateObject private var generationQueue = GenerationQueue.shared

    var onSelectNewProject: () -> Void
    var onSelectBook: (Audiobook) -> Void

    @State private var searchText = ""
    @State private var selectedSort = LibrarySortOption.recentlyAdded
    
    @State private var bookToEdit: Audiobook?
    @State private var showGenerationProgressSheetFor: Audiobook?
    @State private var bookToDelete: Audiobook?


    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: AurisSpacing.xl, alignment: .top),
        count: 5
    )

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                    headerSection
                    searchBar
                    gridSection
                }
                .padding(.horizontal, AurisSpacing.xl)
                .padding(.top, AurisSpacing.xl)
                .padding(.bottom, AurisSpacing.lg)
            }
        }
        .background(AurisColors.background)
        .sheet(item: $bookToEdit) { book in
            EditBookView(book: book, onCancel: {
                bookToEdit = nil
            }, onSaved: { _ in
                bookToEdit = nil
            })
        }
        .sheet(item: $showGenerationProgressSheetFor) { book in
            GenerationProgressView(audiobookID: book.id) {
                showGenerationProgressSheetFor = nil
            }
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
    }

    private var headerSection: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                Text("The Library")
                    .font(AurisFonts.displayTitle)
                    .tracking(AurisFonts.displayTitleTracking)
                    .foregroundStyle(AurisColors.textPrimary)

                Text("\(dataStore.audiobooks.count) items in your collection")
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.textSecondary)
            }

            Spacer()

            Menu {
                ForEach(LibrarySortOption.allCases, id: \.self) { option in
                    Button {
                        selectedSort = option
                    } label: {
                        if option == selectedSort {
                            Label(option.label, systemImage: "checkmark")
                        } else {
                            Text(option.label)
                        }
                    }
                }
            } label: {
                HStack(spacing: AurisSpacing.sm) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                    Text(selectedSort.label)
                        .font(AurisFonts.caption)
                }
                .foregroundStyle(AurisColors.textSecondary)
                .padding(.horizontal, AurisSpacing.sm)
                .padding(.vertical, AurisSpacing.xs)
                .background(AurisColors.surface)
                .clipShape(Capsule())
                .overlay {
                    Capsule()
                        .stroke(AurisColors.border)
                }
            }
            .menuStyle(.borderlessButton)
            .accessibilityLabel("Sort library")
        }
    }

    private var searchBar: some View {
        HStack(spacing: AurisSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(AurisColors.textTertiary)
                .accessibilityHidden(true)

            TextField(
                "",
                text: $searchText,
                prompt: Text("Search your collection...")
                    .font(AurisFonts.headingSerifItalic)
                    .tracking(AurisFonts.headingSerifItalicTracking)
                    .foregroundStyle(AurisColors.accentLight)
            )
            .textFieldStyle(.plain)
            .font(AurisFonts.body)
            .foregroundStyle(AurisColors.textPrimary)
        }
        .padding(.horizontal, AurisSpacing.lg)
        .frame(height: 52)
        .background(AurisColors.surface)
        .clipShape(Capsule())
        .overlay {
            Capsule()
                .stroke(AurisColors.border)
        }
        .aurisShadow(AurisShadows.cardShadow)
    }

    @ViewBuilder
    private var gridSection: some View {
        if dataStore.audiobooks.isEmpty {
            VStack(spacing: AurisSpacing.md) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(AurisColors.accentLight.opacity(0.8))
                    .padding(.bottom, AurisSpacing.sm)
                
                Text("Your library is empty. Add your first volume.")
                    .font(AurisFonts.headingSerif)
                    .foregroundStyle(AurisColors.textSecondary)
                
                Button(action: onSelectNewProject) {
                    Text("Add Volume")
                        .font(AurisFonts.bodyBold)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, AurisSpacing.xl)
                        .padding(.vertical, AurisSpacing.sm)
                        .background(AurisColors.accent)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 100)
        } else {
            LazyVGrid(columns: columns, alignment: .leading, spacing: AurisSpacing.xxl) {
                AddVolumeCard(action: onSelectNewProject)

                ForEach(filteredAndSortedBooks) { book in
                BookCard(book: book) {
                    onSelectBook(book)
                }
                .contextMenu {
                    Button("Open") {
                        onSelectBook(book)
                    }
                    Button("Generate All Chapters") {
                        generateAllChapters(for: book)
                    }
                    Button("Edit Details") {
                        bookToEdit = book
                    }
                    Button("Export Audiobook...") {
                        exportAudiobook(book)
                    }
                    Divider()
                    Button("Delete from Library", role: .destructive) {
                        bookToDelete = book
                    }
                }
            }
        }
        }
    }
    private var filteredAndSortedBooks: [Audiobook] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        let filtered: [Audiobook]
        if query.isEmpty {
            filtered = dataStore.audiobooks
        } else {
            filtered = dataStore.audiobooks.filter { book in
                book.title.localizedCaseInsensitiveContains(query)
                    || book.author.localizedCaseInsensitiveContains(query)
            }
        }

        switch selectedSort {
        case .recentlyAdded:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        case .titleAscending:
            return filtered.sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .authorAscending:
            return filtered.sorted {
                $0.author.localizedCaseInsensitiveCompare($1.author) == .orderedAscending
            }
        }
    }

    private func generateAllChapters(for book: Audiobook) {
        guard let voiceURL = resolveVoiceProfileURL(for: book) else {
            ToastManager.shared.showToast(message: "No voice profile selected. Set one in Settings or assign a profile to this book.", style: .error)
            return
        }

        let chaptersToGenerate = book.chapters.filter {
            !($0.generationStatus == .completed && $0.audioFileURL != nil)
        }

        if !chaptersToGenerate.isEmpty {
            generationQueue.enqueueChapters(chaptersToGenerate, of: book, voiceProfileURL: voiceURL)
        }

        showGenerationProgressSheetFor = book
    }

    private func resolveVoiceProfileURL(for audiobook: Audiobook) -> URL? {
        let profileID = audiobook.voiceProfileID ?? dataStore.settings.defaultVoiceProfileID
        guard let profileID else { return nil }
        return dataStore.voiceProfiles.first(where: { $0.id == profileID })?.referenceAudioURL
    }

    private func exportAudiobook(_ book: Audiobook) {
        let panel = NSSavePanel()
        panel.prompt = "Export"
        panel.nameFieldStringValue = book.title
        panel.allowedContentTypes = [.zip, .init("com.apple.m4b-audio") ?? .audio]
        
        if panel.runModal() == .OK, let url = panel.url {
            let format: ExportFormat = url.pathExtension.lowercased() == "zip" ? .zip : .m4b
            Task {
                do {
                    try await ExportService.shared.export(audiobook: book, to: url, format: format)
                    ToastManager.shared.showToast(message: "Export completed successfully.", style: .success)
                } catch {
                    ToastManager.shared.showToast(message: "Export failed: \(error.localizedDescription)", style: .error)
                }
            }
        }
    }
}

private enum LibrarySortOption: CaseIterable {
    case recentlyAdded
    case titleAscending
    case authorAscending

    var label: String {
        switch self {
        case .recentlyAdded:
            return "Recently Added"
        case .titleAscending:
            return "Title A-Z"
        case .authorAscending:
            return "Author A-Z"
        }
    }
}

private struct AddVolumeCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                ZStack {
                    RoundedRectangle(cornerRadius: AurisRadius.card)
                        .fill(AurisColors.backgroundSecondary)

                    RoundedRectangle(cornerRadius: AurisRadius.card)
                        .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [6, 6]))
                        .foregroundStyle(AurisColors.borderStrong)

                    VStack(spacing: AurisSpacing.sm) {
                        Image(systemName: "plus")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(AurisColors.accentLight)
                            .frame(width: 44, height: 44)
                            .background(AurisColors.surface)
                            .clipShape(Circle())
                    }
                }
                .aspectRatio(3.0 / 5.0, contentMode: .fit)

                Text("Add Volume")
                    .font(AurisFonts.headingSerifItalic)
                    .tracking(AurisFonts.headingSerifItalicTracking)
                    .foregroundStyle(AurisColors.accentLight)
                    .lineLimit(2)
            }
        }
        .buttonStyle(.plain)
    }
}

private struct BookCard: View {
    let book: Audiobook
    let onTap: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                ZStack(alignment: .bottomLeading) {
                    coverView
                        .aspectRatio(3.0 / 5.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: AurisRadius.subtle))

                    if let progress {
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Rectangle()
                                    .fill(AurisColors.borderStrong)
                                Rectangle()
                                    .fill(AurisColors.accent)
                                    .frame(width: proxy.size.width * progress)
                            }
                        }
                        .frame(height: 4)
                        .clipShape(RoundedRectangle(cornerRadius: AurisRadius.subtle))
                        .padding(.horizontal, 0)
                    }
                }

                Text(book.title)
                    .font(AurisFonts.headingSerif)
                    .tracking(AurisFonts.headingSerifTracking)
                    .foregroundStyle(AurisColors.textPrimary)
                    .lineLimit(2)

                Text(book.author)
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.textTertiary)
                    .lineLimit(1)
            }
            .scaleEffect(isHovered ? 1.02 : 1.0)
            .animation(.easeOut(duration: 0.18), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    @ViewBuilder
    private var coverView: some View {
        if let coverURL = book.coverImageURL {
            AsyncLocalImage(url: coverURL, fallbackColorHex: book.coverColor)
        } else {
            RoundedRectangle(cornerRadius: AurisRadius.subtle)
                .fill(Color(hex: book.coverColor).opacity(0.85))
                .overlay {
                    Image(systemName: "book.closed")
                        .font(.system(size: 24, weight: .regular))
                        .foregroundStyle(AurisColors.surface.opacity(0.9))
                }
        }
    }

    private var progress: CGFloat? {
        guard !book.chapters.isEmpty else { return nil }

        let completed = book.chapters.filter { $0.generationStatus == .completed }.count
        guard completed > 0 else { return nil }

        let ratio = CGFloat(completed) / CGFloat(book.chapters.count)
        return min(max(ratio, 0), 1)
    }
}

private struct AsyncLocalImage: View {
    let url: URL
    let fallbackColorHex: String
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: AurisRadius.subtle)
                    .fill(Color(hex: fallbackColorHex).opacity(0.85))
            }
        }
        .onAppear {
            Task {
                if let loadedImage = NSImage(contentsOf: url) {
                    await MainActor.run {
                        self.image = loadedImage
                    }
                }
            }
        }
    }
}
