import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    enum Tab: Hashable {
        case general
        case model
        case storage
        case about
    }

    @StateObject private var dataStore = DataStore.shared
    @State private var selectedTab: Tab = .general

    @State private var isDownloadingModel = false
    @State private var downloadProgress: Double = 0
    @State private var modelMessage: String?

    @State private var audioCacheSizeBytes: Int64 = 0
    @State private var storageMessage: String?

    var onDone: () -> Void

    private let bindingColorOptions: [(name: String, hex: String)] = [
        ("Claret", "#7F1D1D"),
        ("Chestnut", "#8B4513"),
        ("Marine", "#1D4E89"),
        ("Forest", "#1F6F50"),
        ("Violet", "#5B3E8C")
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $selectedTab) {
                generalTab
                    .tabItem {
                        Label("General", systemImage: "gearshape")
                    }
                    .tag(Tab.general)

                modelTab
                    .tabItem {
                        Label("Model", systemImage: "cpu")
                    }
                    .tag(Tab.model)

                storageTab
                    .tabItem {
                        Label("Storage", systemImage: "externaldrive")
                    }
                    .tag(Tab.storage)

                aboutTab
                    .tabItem {
                        Label("About", systemImage: "info.circle")
                    }
                    .tag(Tab.about)
            }
            .tabViewStyle(.sidebarAdaptable)

            Divider()

            HStack {
                Spacer()
                Button("Done") {
                    onDone()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(AurisColors.accent)
            }
            .padding(AurisSpacing.md)
            .background(AurisColors.backgroundSecondary.opacity(0.35))
        }
        .background(AurisColors.background)
        .onAppear {
            recalculateAudioCacheSize()
        }
    }

    private var generalTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                tabHeader(
                    title: "General",
                    subtitle: "Set defaults for voice, reading preferences, and launch behavior."
                )

                settingsCard {
                    VStack(alignment: .leading, spacing: AurisSpacing.md) {
                        Text("Default Voice Profile")
                            .font(AurisFonts.bodyBold)
                            .foregroundStyle(AurisColors.textPrimary)

                        Picker("Default Voice Profile", selection: defaultVoiceProfileBinding) {
                            Text("None")
                                .tag(Optional<UUID>.none)

                            ForEach(dataStore.voiceProfiles.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })) { profile in
                                Text(profile.name)
                                    .tag(Optional(profile.id))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                }

                settingsCard {
                    VStack(alignment: .leading, spacing: AurisSpacing.md) {
                        Text("Default Binding Color")
                            .font(AurisFonts.bodyBold)
                            .foregroundStyle(AurisColors.textPrimary)

                        Picker("Default Binding Color", selection: defaultBindingColorBinding) {
                            ForEach(bindingColorOptions, id: \.hex) { option in
                                HStack(spacing: AurisSpacing.sm) {
                                    Circle()
                                        .fill(Color(hex: option.hex))
                                        .frame(width: 10, height: 10)
                                    Text(option.name)
                                }
                                .tag(option.hex)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)

                        HStack(spacing: AurisSpacing.sm) {
                            Circle()
                                .fill(Color(hex: dataStore.settings.defaultBindingColor))
                                .frame(width: 14, height: 14)
                            Text(dataStore.settings.defaultBindingColor)
                                .font(AurisFonts.small)
                                .foregroundStyle(AurisColors.textSecondary)
                        }
                    }
                }

                settingsCard {
                    VStack(alignment: .leading, spacing: AurisSpacing.md) {
                        Text("Reading Font Size")
                            .font(AurisFonts.bodyBold)
                            .foregroundStyle(AurisColors.textPrimary)

                        Picker("Reading Font Size", selection: readingFontSizeBinding) {
                            ForEach(ReadingFontSizePreference.allCases, id: \.self) { option in
                                Text(option.label).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                settingsCard {
                    Toggle("Open at Login", isOn: openAtLoginBinding)
                        .font(AurisFonts.body)
                        .foregroundStyle(AurisColors.textPrimary)
                        .toggleStyle(.switch)
                }
            }
            .padding(AurisSpacing.xl)
        }
    }

    private var modelTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                tabHeader(
                    title: "Model",
                    subtitle: "Manage your local F5-TTS model package and status."
                )

                settingsCard {
                    VStack(alignment: .leading, spacing: AurisSpacing.md) {
                        Text("F5-TTS v\(dataStore.settings.modelVersion ?? "main")")
                            .font(AurisFonts.headingSerif)
                            .tracking(AurisFonts.headingSerifTracking)
                            .foregroundStyle(AurisColors.textPrimary)

                        HStack(spacing: AurisSpacing.sm) {
                            Circle()
                                .fill(dataStore.settings.modelIsDownloaded ? Color.green : Color.red)
                                .frame(width: 10, height: 10)

                            Text(dataStore.settings.modelIsDownloaded ? "Downloaded" : "Not Downloaded")
                                .font(AurisFonts.caption)
                                .foregroundStyle(AurisColors.textSecondary)
                        }

                        if isDownloadingModel {
                            VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                                ProgressView(value: downloadProgress, total: 1)
                                    .progressViewStyle(.linear)
                                    .tint(AurisColors.accent)
                                    .frame(maxWidth: 300)
                                Text("Downloading... \(Int(downloadProgress * 100))%")
                                    .font(AurisFonts.small)
                                    .foregroundStyle(AurisColors.textSecondary)
                            }
                        } else if !dataStore.settings.modelIsDownloaded {
                            Button {
                                Task { await downloadModel() }
                            } label: {
                                HStack(spacing: AurisSpacing.sm) {
                                    Image(systemName: "arrow.down.circle")
                                    Text("Download Model")
                                }
                                .padding(.horizontal, AurisSpacing.md)
                                .padding(.vertical, AurisSpacing.sm)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(AurisColors.accent)
                        }

                        if let modelMessage {
                            Text(modelMessage)
                                .font(AurisFonts.small)
                                .foregroundStyle(AurisColors.textSecondary)
                        }
                    }
                }

                settingsCard {
                    VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                        Text("Model Size")
                            .font(AurisFonts.bodyBold)
                            .foregroundStyle(AurisColors.textPrimary)

                        Text("~900 MB (varies by runtime cache and package updates)")
                            .font(AurisFonts.caption)
                            .foregroundStyle(AurisColors.textSecondary)

                        Divider()

                        Text("Storage Location")
                            .font(AurisFonts.bodyBold)
                            .foregroundStyle(AurisColors.textPrimary)

                        Text(Persistence.audioCacheDirectory.path)
                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                            .foregroundStyle(AurisColors.textSecondary)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(AurisSpacing.xl)
        }
    }

    private var storageTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                tabHeader(
                    title: "Storage",
                    subtitle: "Inspect cache usage and manage generated audio artifacts."
                )

                settingsCard {
                    VStack(alignment: .leading, spacing: AurisSpacing.md) {
                        Text("Total Audio Cache")
                            .font(AurisFonts.bodyBold)
                            .foregroundStyle(AurisColors.textPrimary)

                        Text(formatBytes(audioCacheSizeBytes))
                            .font(AurisFonts.headingSerif)
                            .tracking(AurisFonts.headingSerifTracking)
                            .foregroundStyle(AurisColors.textPrimary)

                        HStack(spacing: AurisSpacing.sm) {
                            Button("Clear Regenerated Audio") {
                                clearRegeneratedAudio()
                            }
                            .buttonStyle(.bordered)

                            Button("Refresh") {
                                recalculateAudioCacheSize()
                            }
                            .buttonStyle(.bordered)
                        }

                        if let storageMessage {
                            Text(storageMessage)
                                .font(AurisFonts.small)
                                .foregroundStyle(AurisColors.textSecondary)
                        }
                    }
                }

                settingsCard {
                    VStack(alignment: .leading, spacing: AurisSpacing.md) {
                        Text("App Support Folder")
                            .font(AurisFonts.bodyBold)
                            .foregroundStyle(AurisColors.textPrimary)

                        Text(Persistence.appSupportDirectory.path)
                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                            .foregroundStyle(AurisColors.textSecondary)
                            .textSelection(.enabled)

                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([Persistence.appSupportDirectory])
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .padding(AurisSpacing.xl)
        }
    }

    private var aboutTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                tabHeader(
                    title: "About",
                    subtitle: "Auris information, build details, and project links."
                )

                settingsCard {
                    HStack(alignment: .top, spacing: AurisSpacing.md) {
                        appIcon
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 16))

                        VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                            Text("Auris")
                                .font(AurisFonts.headingSerif)
                                .tracking(AurisFonts.headingSerifTracking)
                                .foregroundStyle(AurisColors.textPrimary)

                            Text("Version \(appVersion) (Build \(appBuild))")
                                .font(AurisFonts.caption)
                                .foregroundStyle(AurisColors.textSecondary)
                        }
                    }
                }

                settingsCard {
                    VStack(alignment: .leading, spacing: AurisSpacing.md) {
                        Link(destination: URL(string: "https://github.com")!) {
                            Label("View on GitHub", systemImage: "link")
                        }

                        Link(destination: URL(string: "https://github.com/issues")!) {
                            Label("Report an Issue", systemImage: "exclamationmark.bubble")
                        }
                    }
                    .font(AurisFonts.body)
                }
            }
            .padding(AurisSpacing.xl)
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

    private func tabHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: AurisSpacing.xs) {
            Text(title)
                .font(AurisFonts.displayTitle)
                .tracking(AurisFonts.displayTitleTracking)
                .foregroundStyle(AurisColors.textPrimary)

            Text(subtitle)
                .font(AurisFonts.caption)
                .foregroundStyle(AurisColors.textSecondary)
        }
    }

    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(AurisSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AurisColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(AurisColors.border)
            }
    }

    private var defaultVoiceProfileBinding: Binding<UUID?> {
        Binding(
            get: { dataStore.settings.defaultVoiceProfileID },
            set: { newValue in
                updateSettings(defaultVoiceProfileID: newValue)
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
        defaultVoiceProfileID: UUID?? = nil,
        defaultBindingColor: String? = nil,
        modelIsDownloaded: Bool? = nil,
        modelVersion: String?? = nil,
        readingFontSizePreference: ReadingFontSizePreference? = nil,
        openAtLoginEnabled: Bool? = nil
    ) {
        let current = dataStore.settings
        let updated = AppSettings(
            defaultVoiceProfileID: defaultVoiceProfileID ?? current.defaultVoiceProfileID,
            defaultBindingColor: defaultBindingColor ?? current.defaultBindingColor,
            modelIsDownloaded: modelIsDownloaded ?? current.modelIsDownloaded,
            modelVersion: modelVersion ?? current.modelVersion,
            readingFontSizePreference: readingFontSizePreference ?? current.readingFontSizePreference,
            openAtLoginEnabled: openAtLoginEnabled ?? current.openAtLoginEnabled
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
                    audioURL.pathExtension.lowercased() == "wav"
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
                    voiceProfileID: book.voiceProfileID,
                    createdAt: book.createdAt,
                    lastOpenedAt: book.lastOpenedAt
                )
                dataStore.updateAudiobook(updatedBook)
            }
        }

        recalculateAudioCacheSize()
        storageMessage = removedFiles == 0
            ? "No generated chapter WAV files found."
            : "Removed \(removedFiles) generated chapter WAV file\(removedFiles == 1 ? "" : "s")."
    }

    private func downloadModel() async {
        isDownloadingModel = true
        modelMessage = nil
        downloadProgress = 0

        do {
            let modelsDirectory = Persistence.appSupportDirectory.appendingPathComponent("models", isDirectory: true)
            try await ModelDownloadService.shared.downloadModel(to: modelsDirectory) { fraction in
                Task { @MainActor in
                    downloadProgress = fraction
                }
            }
            updateSettings(
                modelIsDownloaded: true,
                modelVersion: dataStore.settings.modelVersion ?? "main"
            )
            modelMessage = "Model downloaded and ready to use."
        } catch {
            modelMessage = ModelDownloadService.shared.displayMessage(for: error)
        }

        isDownloadingModel = false
    }

    private func syncOpenAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            storageMessage = "Open at Login update failed: \(error.localizedDescription)"
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private var appBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
