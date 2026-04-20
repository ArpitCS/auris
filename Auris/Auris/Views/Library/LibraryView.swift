import AppKit
import SwiftUI

struct LibraryView: View {
    @StateObject var dataStore = DataStore.shared

    var onSelectNewProject: () -> Void
    var onSelectBook: (Audiobook) -> Void

    @State private var searchText = ""
    @State private var selectedSort = LibrarySortOption.recentlyAdded
    @AppStorage("auris.darkModeEnabled") private var darkModeEnabled = false

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: AurisSpacing.xl, alignment: .top),
        count: 5
    )

    var body: some View {
        VStack(spacing: 0) {
            topBar

            ScrollView {
                VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                    headerSection
                    searchBar
                    gridSection
                }
                .padding(.horizontal, AurisSpacing.xl)
                .padding(.vertical, AurisSpacing.lg)
            }
        }
        .background(AurisColors.background)
        .ignoresSafeArea(.container, edges: .top)
        .onAppear {
            applyAppearance()
        }
        .onChange(of: darkModeEnabled) { _, _ in
            applyAppearance()
        }
    }

    private var topBar: some View {
        HStack {
            Spacer()

            Button(action: { darkModeEnabled.toggle() }) {
                Image(systemName: darkModeEnabled ? "moon.fill" : "sun.max.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AurisColors.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(AurisColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
            }
            .buttonStyle(.plain)
            .help("Toggle dark mode")
        }
        .padding(.horizontal, AurisSpacing.xl)
        .frame(height: 64)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AurisColors.border)
                .frame(height: 1)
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
        }
    }

    private var searchBar: some View {
        HStack(spacing: AurisSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(AurisColors.textTertiary)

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

    private var gridSection: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: AurisSpacing.xxl) {
            AddVolumeCard(action: onSelectNewProject)

            ForEach(filteredAndSortedBooks) { book in
                BookCard(book: book) {
                    onSelectBook(book)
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

    private func applyAppearance() {
        NSApp.appearance = darkModeEnabled ? NSAppearance(named: .darkAqua) : NSAppearance(named: .aqua)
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
        if let coverURL = book.coverImageURL,
            let image = NSImage(contentsOf: coverURL)
        {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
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
