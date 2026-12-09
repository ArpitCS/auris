import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    enum Tab: String, Hashable, CaseIterable, Identifiable {
        case general, model, pronunciation, storage, about

        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: return "General"
            case .model: return "Voice Model"
            case .pronunciation: return "Pronunciation"
            case .storage: return "Storage"
            case .about: return "About"
            }
        }

        var icon: String {
            switch self {
            case .general: return "slider.horizontal.3"
            case .model: return "cpu"
            case .pronunciation: return "text.bubble"
            case .storage: return "externaldrive"
            case .about: return "info.circle"
            }
        }

        var subtitle: String {
            switch self {
            case .general: return "Defaults for narration, covers and reading."
            case .model: return "The on-device voice model. Everything runs locally; nothing is sent to a server."
            case .pronunciation: return "Teach the narrator how to say names and unusual words."
            case .storage: return "Generated audio and where Auris keeps its files."
            case .about: return "Version and project links."
            }
        }
    }

    @EnvironmentObject var dataStore: DataStore
    @EnvironmentObject var ttsEngine: TTSEngine
    @State private var selectedTab: Tab = .general

    @State private var isDownloadingModel = false
    @State private var downloadProgress: Double = 0

    @State private var audioCacheSizeBytes: Int64 = 0
    @State private var confirmDeleteModel = false
    @State private var confirmClearAudio = false

    var onDone: () -> Void

    private let bindingColorOptions: [(name: String, hex: String)] = [
        ("Claret", "#7F1D1D"),
        ("Chestnut", "#8B4513"),
        ("Marine", "#1D4E89"),
        ("Forest", "#1F6F50"),
        ("Violet", "#5B3E8C")
    ]

    var body: some View {
        HStack(spacing: 0) {
            navigation
                .frame(width: 232)

            Rectangle().fill(AurisColors.borderStrong).frame(width: 1)

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                    Text(selectedTab.title)
                        .font(AurisFonts.displayTitle)
                        .tracking(AurisFonts.displayTitleTracking)
                        .foregroundStyle(AurisColors.textPrimary)
                    Text(selectedTab.subtitle)
                        .font(AurisFonts.caption)
                        .foregroundStyle(AurisColors.textSecondary)
                }
                .padding(.horizontal, AurisSpacing.xl)
                .padding(.top, AurisSpacing.xl)
                .padding(.bottom, AurisSpacing.md)

                ScrollView {
                    VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                        switch selectedTab {
                        case .general: generalTab
                        case .model: modelTab
                        case .pronunciation: PronunciationEditor()
                        case .storage: storageTab
                        case .about: aboutTab
                        }
                    }
                    .frame(maxWidth: 640, alignment: .leading)
                    .padding(.horizontal, AurisSpacing.xl)
                    .padding(.bottom, AurisSpacing.xl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AurisColors.background)
        }
        .background(AurisColors.background)
        .tint(AurisColors.accent)
        .onAppear { recalculateAudioCacheSize() }
        .confirmationDialog("Delete the voice model?", isPresented: $confirmDeleteModel) {
            Button("Delete Model", role: .destructive) { Task { await deleteModel() } }
        } message: {
            Text("You'll need to download it again (~\(TTSEngine.approximateDownloadMB) MB) before generating audio.")
        }
        .confirmationDialog("Clear all generated audio?", isPresented: $confirmClearAudio) {
            Button("Clear Audio", role: .destructive) { clearRegeneratedAudio() }
        } message: {
            Text("Chapters go back to text-only. You can regenerate them at any time.")
        }
    }

    // MARK: - Navigation

    private var navigation: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.lg) {
            VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                Text("Auris")
                    .font(AurisFonts.brandTitle)
                    .foregroundStyle(AurisColors.accent)
                Text("Settings")
                    .font(AurisFonts.small)
                    .foregroundStyle(AurisColors.textSecondary)
            }

            VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                ForEach(Tab.allCases) { tab in
                    Button { selectedTab = tab } label: {
                        HStack(spacing: AurisSpacing.sm) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 15))
                                .frame(width: 18)
                            Text(tab.title).font(AurisFonts.body)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(selectedTab == tab ? AurisColors.accent : AurisColors.textPrimary)
                        .padding(.horizontal, AurisSpacing.sm)
                        .padding(.vertical, AurisSpacing.sm)
                        .background(selectedTab == tab ? AurisColors.sidebarActiveBackground : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            Button(action: onDone) {
                Text("Done")
                    .font(AurisFonts.bodyBold)
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AurisSpacing.sm)
                    .background(AurisColors.accent)
                    .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
        }
        .padding(AurisSpacing.md)
        .padding(.top, AurisSpacing.sm)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(AurisColors.backgroundSecondary)
    }

    // MARK: - General

    @ViewBuilder
    private var generalTab: some View {
        SettingsSection("Narration") {
            SettingsRow("Default voice", subtitle: "Used for new audiobooks. Change per book in Edit Details.") {
                Picker("Default voice", selection: defaultVoiceBinding) {
                    ForEach(KokoroVoice.all) { voice in
                        Text("\(voice.name) (\(voice.subtitle))").tag(voice.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
        }

        SettingsSection("Appearance") {
            SettingsRow("Default cover colour", subtitle: "Starting binding colour for new projects.") {
                HStack(spacing: 10) {
                    ForEach(bindingColorOptions, id: \.hex) { option in
                        let selected = dataStore.settings.defaultBindingColor.uppercased() == option.hex.uppercased()
                        Button { updateSettings(defaultBindingColor: option.hex) } label: {
                            Circle()
                                .fill(Color(hex: option.hex))
                                .frame(width: 22, height: 22)
                                .overlay {
                                    Circle().stroke(AurisColors.accent, lineWidth: selected ? 2 : 0).padding(-4)
                                }
                        }
                        .buttonStyle(.plain)
                        .help(option.name)
                        .accessibilityLabel(option.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(4)
            }
            SettingsDivider()
            SettingsRow("Reading text size") {
                Picker("Reading text size", selection: readingFontSizeBinding) {
                    ForEach(ReadingFontSizePreference.allCases, id: \.self) { option in
                        Text(option.label).tag(option)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 210)
            }
        }

        SettingsSection("Startup") {
            SettingsRow("Open at login") {
                Toggle("Open at login", isOn: openAtLoginBinding)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
    }

    // MARK: - Model

    @ViewBuilder
    private var modelTab: some View {
        SettingsSection("Installed model") {
            VStack(alignment: .leading, spacing: AurisSpacing.md) {
                HStack(alignment: .firstTextBaseline) {
                    Text(KokoroModelStore.displayName)
                        .font(AurisFonts.headingSerif)
                        .tracking(AurisFonts.headingSerifTracking)
                        .foregroundStyle(AurisColors.textPrimary)
                    Spacer()
                    SettingsPill(
                        text: ttsEngine.isModelInstalled ? "Ready" : "Not downloaded",
                        color: ttsEngine.isModelInstalled ? .green : AurisColors.textSecondary
                    )
                }

                if isDownloadingModel {
                    VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                        ProgressView(value: downloadProgress, total: 1)
                            .progressViewStyle(.linear)
                            .tint(AurisColors.accent)
                        Text("Downloading\u{2026} \(Int(downloadProgress * 100))%")
                            .font(AurisFonts.small)
                            .foregroundStyle(AurisColors.textSecondary)
                    }
                } else if !ttsEngine.isModelInstalled {
                    SettingsButton("Download Model (~\(TTSEngine.approximateDownloadMB) MB)", icon: "arrow.down.circle", prominent: true) {
                        Task { await downloadModel() }
                    }
                }
            }
            .padding(AurisSpacing.lg)

            SettingsDivider()
            SettingsRow("Size on disk") {
                Text(ttsEngine.isModelInstalled
                    ? formatBytes(KokoroModelStore.installedSizeBytes())
                    : "\u{2014}")
                    .font(AurisFonts.body)
                    .foregroundStyle(AurisColors.textSecondary)
            }
            SettingsDivider()
            SettingsRow("Location", subtitle: KokoroModelStore.directory.path, monospacedSubtitle: true) {
                SettingsButton("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([KokoroModelStore.directory])
                }
            }
        }

        if ttsEngine.isModelInstalled {
            SettingsSection("Danger zone", footer: "You can download the model again at any time. Existing audio is kept.") {
                SettingsRow("Delete model") {
                    SettingsButton("Delete\u{2026}", destructive: true) {
                        confirmDeleteModel = true
                    }
                }
            }
        }
    }

    // MARK: - Storage

    @ViewBuilder
    private var storageTab: some View {
        SettingsSection("Generated audio") {
            VStack(alignment: .leading, spacing: AurisSpacing.md) {
                Text(formatBytes(audioCacheSizeBytes))
                    .font(AurisFonts.displayTitle)
                    .tracking(AurisFonts.displayTitleTracking)
                    .foregroundStyle(AurisColors.textPrimary)
                Text("Chapter audio across \(dataStore.audiobooks.count) book\(dataStore.audiobooks.count == 1 ? "" : "s").")
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.textSecondary)
                HStack(spacing: AurisSpacing.sm) {
                    SettingsButton("Clear Generated Audio", destructive: true) { confirmClearAudio = true }
                    SettingsButton("Refresh") { recalculateAudioCacheSize() }
                }
            }
            .padding(AurisSpacing.lg)
        }

        SettingsSection("Files") {
            SettingsRow("App support folder", subtitle: Persistence.appSupportDirectory.path, monospacedSubtitle: true) {
                SettingsButton("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Persistence.appSupportDirectory])
                }
            }
        }
    }

    // MARK: - About

    @ViewBuilder
    private var aboutTab: some View {
        SettingsSection {
            HStack(spacing: AurisSpacing.md) {
                appIcon
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Auris")
                        .font(AurisFonts.headingSerif)
                        .tracking(AurisFonts.headingSerifTracking)
                        .foregroundStyle(AurisColors.textPrimary)
                    Text("Version \(appVersion) (Build \(appBuild))")
                        .font(AurisFonts.caption)
                        .foregroundStyle(AurisColors.textSecondary)
                    Text("Turns books into audiobooks, fully on your Mac.")
                        .font(AurisFonts.small)
                        .foregroundStyle(AurisColors.textSecondary)
                }
                Spacer()
            }
            .padding(AurisSpacing.lg)
        }

        SettingsSection("Links") {
            SettingsRow("Source code") {
                Link("GitHub", destination: URL(string: "https://github.com")!)
                    .font(AurisFonts.body)
            }
            SettingsDivider()
            SettingsRow("Found a problem?") {
                Link("Report an issue", destination: URL(string: "https://github.com/issues")!)
                    .font(AurisFonts.body)
            }
        }
    }

    private var appIcon: some View {
        Group {
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "book.closed")
                    .resizable()
                    .scaledToFit()
                    .padding(18)
                    .foregroundStyle(AurisColors.accent)
                    .background(AurisColors.backgroundSecondary)
            }
        }
    }

    private var defaultVoiceBinding: Binding<String> {
        Binding(
            get: { dataStore.settings.voiceID },
            set: { newValue in
                updateSettings(voiceID: newValue)
            }
        )
    }

    private var defaultBindingColorBinding: Binding<String> {
        Binding(
            get: { dataStore.settings.defaultBindingColor },
            set: { newValue in
                updateSettings(defaultBindingColor: newValue)
            }
        )
    }

    private var readingFontSizeBinding: Binding<ReadingFontSizePreference> {
        Binding(
            get: { dataStore.settings.readingFontSizePreference },
            set: { newValue in
                updateSettings(readingFontSizePreference: newValue)
            }
        )
    }

    private var openAtLoginBinding: Binding<Bool> {
        Binding(
            get: { dataStore.settings.openAtLoginEnabled },
            set: { newValue in
                updateSettings(openAtLoginEnabled: newValue)
                syncOpenAtLogin(newValue)
            }
        )
    }

    private func updateSettings(
        voiceID: String? = nil,
        defaultBindingColor: String? = nil,
        modelVersion: String?? = nil,
        readingFontSizePreference: ReadingFontSizePreference? = nil,
        openAtLoginEnabled: Bool? = nil
    ) {
        let current = dataStore.settings
        let updated = AppSettings(
            defaultBindingColor: defaultBindingColor ?? current.defaultBindingColor,
            modelVersion: modelVersion ?? current.modelVersion,
            readingFontSizePreference: readingFontSizePreference ?? current.readingFontSizePreference,
            openAtLoginEnabled: openAtLoginEnabled ?? current.openAtLoginEnabled,
            voiceID: voiceID ?? current.voiceID
        )
        dataStore.updateSettings(updated)
    }

    private func formatBytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    private func recalculateAudioCacheSize() {
        let total = directorySize(at: Persistence.audioCacheDirectory)
        audioCacheSizeBytes = total
    }

    private func directorySize(at url: URL) -> Int64 {
        var total: Int64 = 0
        let resourceKeys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]

        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsHiddenFiles],
            errorHandler: nil
        ) else {
            return 0
        }

        for case let fileURL as URL in enumerator {
            guard
                let values = try? fileURL.resourceValues(forKeys: resourceKeys),
                values.isRegularFile == true,
                let size = values.fileSize
            else {
                continue
            }

            total += Int64(size)
        }

        return total
    }

    private func clearRegeneratedAudio() {
        let fileManager = FileManager.default
        var removedFiles = 0

        for book in dataStore.audiobooks {
            var didChangeBook = false

            let updatedChapters = book.chapters.map { chapter -> Chapter in
                guard
                    chapter.generationStatus == .completed,
                    let audioURL = chapter.audioFileURL,
                    ["wav", "m4a"].contains(audioURL.pathExtension.lowercased())
                else {
                    return chapter
                }

                do {
                    if fileManager.fileExists(atPath: audioURL.path) {
                        try fileManager.removeItem(at: audioURL)
                        removedFiles += 1
                    }

                    didChangeBook = true
                    return Chapter(
                        id: chapter.id,
                        audiobookID: chapter.audiobookID,
                        index: chapter.index,
                        title: chapter.title,
                        rawText: chapter.rawText,
                        audioFileURL: nil,
                        durationSeconds: nil,
                        generationStatus: .pending,
                        generatedAt: nil
                    )
                } catch {
                    return chapter
                }
            }

            if didChangeBook {
                let updatedBook = Audiobook(
                    id: book.id,
                    title: book.title,
                    author: book.author,
                    coverColor: book.coverColor,
                    coverImageURL: book.coverImageURL,
                    sourceFileURL: book.sourceFileURL,
                    chapters: updatedChapters,
                    voiceID: book.voiceID,
                    createdAt: book.createdAt,
                    lastOpenedAt: book.lastOpenedAt
                )
                dataStore.updateAudiobook(updatedBook)
            }
        }

        recalculateAudioCacheSize()
        if removedFiles > 0 {
            ToastManager.shared.showToast(message: "Removed \(removedFiles) generated chapter audio file\(removedFiles == 1 ? "" : "s").", style: .success)
        } else {
            ToastManager.shared.showToast(message: "No generated chapter audio files found.", style: .success)
        }
    }

    private func downloadModel() async {
        isDownloadingModel = true
        downloadProgress = 0

        do {
            try await ttsEngine.downloadAndLoadModel(downloadProgress: { progress in
                Task { @MainActor in
                    if progress.totalUnitCount > 0 {
                        downloadProgress =
                            Double(progress.completedUnitCount)
                            / Double(progress.totalUnitCount)
                    }
                }
            })
            ToastManager.shared.showToast(message: "Model downloaded and ready to use.", style: .success)
        } catch {
            ToastManager.shared.showToast(message: "Model download failed: \(error.localizedDescription)", style: .error)
        }

        isDownloadingModel = false
    }

    private func deleteModel() async {
        do {
            try await ttsEngine.deleteModel()
            ToastManager.shared.showToast(message: "Voice model deleted.", style: .success)
        } catch {
            ToastManager.shared.showToast(message: "Could not delete the model: \(error.localizedDescription)", style: .error)
        }
    }

    private func syncOpenAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            ToastManager.shared.showToast(message: "Open at Login update failed: \(error.localizedDescription)", style: .error)
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private var appBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
