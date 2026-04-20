import Foundation
import SwiftUI

struct ModelDownloadView: View {
    @StateObject private var dataStore = DataStore.shared

    @State private var phase: DownloadPhase = .idle
    @State private var progress: Double = 0
    @State private var errorMessage: String?

    let onSkip: () -> Void
    let onCompleted: () -> Void

    private let estimatedModelSizeMB = 900

    var body: some View {
        ZStack {
            Color.black.opacity(0.28)
                .ignoresSafeArea()

            VStack(spacing: AurisSpacing.md) {
                Text("Auris")
                    .font(AurisFonts.sidebarBrandTitle)
                    .foregroundStyle(AurisColors.accent)

                VStack(spacing: AurisSpacing.sm) {
                    Text("Download the Voice Model")
                        .font(AurisFonts.headingSerif)
                        .tracking(AurisFonts.headingSerifTracking)
                        .foregroundStyle(AurisColors.textPrimary)

                    Text("F5-TTS runs entirely on-device. Download once (~\(estimatedModelSizeMB) MB), keep your voice data private, and generate speech without sending content to a server.")
                        .font(AurisFonts.body)
                        .foregroundStyle(AurisColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .frame(maxWidth: 420)
                }

                Spacer(minLength: AurisSpacing.sm)

                statusSection

                Spacer(minLength: 0)

                controlsSection
            }
            .padding(AurisSpacing.xl)
            .frame(width: 520, height: 380)
            .background(AurisColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(AurisColors.border)
            }
            .aurisShadow(AurisShadows.floatingShadow)
        }
        .onAppear {
            if dataStore.settings.modelIsDownloaded {
                phase = .ready
            }
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        switch phase {
        case .idle:
            EmptyView()

        case .downloading:
            HStack(spacing: AurisSpacing.sm) {
                ProgressView(value: progress, total: 1)
                    .progressViewStyle(.circular)
                    .controlSize(.regular)

                Text("Downloading... \(Int(progress * 100))%")
                    .font(AurisFonts.bodyBold)
                    .foregroundStyle(AurisColors.textPrimary)
            }

        case .ready:
            HStack(spacing: AurisSpacing.sm) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.green)
                Text("Model Ready")
                    .font(AurisFonts.bodyBold)
                    .foregroundStyle(AurisColors.textPrimary)
            }

        case .failed:
            VStack(spacing: AurisSpacing.xs) {
                Text(errorMessage ?? "Download failed")
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.destructive)
                    .multilineTextAlignment(.center)

                Button("Retry") {
                    Task { await startDownload() }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var controlsSection: some View {
        VStack(spacing: AurisSpacing.sm) {
            Button {
                if phase != .downloading {
                    Task { await startDownload() }
                }
            } label: {
                HStack(spacing: AurisSpacing.sm) {
                    if phase == .downloading {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(primaryButtonTitle)
                        .font(AurisFonts.bodyBold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(AurisColors.accent)
            .disabled(phase == .downloading || phase == .ready)

            Button("Not Now") {
                onSkip()
            }
            .buttonStyle(.plain)
            .font(AurisFonts.caption)
            .foregroundStyle(AurisColors.textSecondary)
            .disabled(phase == .downloading)
        }
    }

    private var primaryButtonTitle: String {
        switch phase {
        case .idle:
            return "Download Now"
        case .downloading:
            return "Downloading"
        case .ready:
            return "Model Ready"
        case .failed:
            return "Download Again"
        }
    }

    @MainActor
    private func startDownload() async {
        phase = .downloading
        progress = 0
        errorMessage = nil

        do {
            let downloader = ModelFileDownloader()
            try await downloader.downloadModel(to: modelsDirectory()) { fraction in
                Task { @MainActor in
                    progress = fraction
                }
            }

            let current = dataStore.settings
            let updated = AppSettings(
                defaultVoiceProfileID: current.defaultVoiceProfileID,
                defaultBindingColor: current.defaultBindingColor,
                modelIsDownloaded: true,
                modelVersion: current.modelVersion ?? "main",
                readingFontSizePreference: current.readingFontSizePreference,
                openAtLoginEnabled: current.openAtLoginEnabled
            )
            dataStore.updateSettings(updated)

            phase = .ready

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                onCompleted()
            }
        } catch {
            phase = .failed
            errorMessage = error.localizedDescription
        }
    }

    private func modelsDirectory() -> URL {
        Persistence.appSupportDirectory
            .appendingPathComponent("models", isDirectory: true)
    }
}

private enum DownloadPhase {
    case idle
    case downloading
    case ready
    case failed
}

private struct ModelFileDescriptor {
    let remoteURL: URL
    let localPath: String
}

private final class ModelFileDownloader {
    private let files: [ModelFileDescriptor] = [
        ModelFileDescriptor(
            remoteURL: URL(string: "https://huggingface.co/lucasnewman/f5-tts-mlx/resolve/main/config.json")!,
            localPath: "config.json"
        ),
        ModelFileDescriptor(
            remoteURL: URL(string: "https://huggingface.co/lucasnewman/f5-tts-mlx/resolve/main/model.safetensors")!,
            localPath: "model.safetensors"
        ),
        ModelFileDescriptor(
            remoteURL: URL(string: "https://huggingface.co/lucasnewman/f5-tts-mlx/resolve/main/vocos/config.json")!,
            localPath: "vocos/config.json"
        ),
        ModelFileDescriptor(
            remoteURL: URL(string: "https://huggingface.co/lucasnewman/f5-tts-mlx/resolve/main/vocos/model.safetensors")!,
            localPath: "vocos/model.safetensors"
        )
    ]

    func downloadModel(
        to destinationDirectory: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        let totalWeight = Double(files.count)

        for (index, file) in files.enumerated() {
            let destination = destinationDirectory.appendingPathComponent(file.localPath)
            try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)

            try await downloadSingleFile(from: file.remoteURL, to: destination) { fileProgress in
                let combined = (Double(index) + fileProgress) / totalWeight
                onProgress(min(max(combined, 0), 1))
            }
        }

        onProgress(1)
    }

    private func downloadSingleFile(
        from remoteURL: URL,
        to localURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let delegate = URLSessionProgressDelegate(onProgress: onProgress)
        let session = URLSession(
            configuration: .default,
            delegate: delegate,
            delegateQueue: nil
        )

        defer {
            session.invalidateAndCancel()
        }

        let tempURL: URL = try await withCheckedThrowingContinuation { continuation in
            delegate.onFinish = { result in
                continuation.resume(with: result)
            }

            let task = session.downloadTask(with: remoteURL)
            task.resume()
        }

        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: localURL.path) {
            try fileManager.removeItem(at: localURL)
        }
        try fileManager.moveItem(at: tempURL, to: localURL)
    }
}

private final class URLSessionProgressDelegate: NSObject, URLSessionDownloadDelegate {
    let onProgress: @Sendable (Double) -> Void
    var onFinish: ((Result<URL, Error>) -> Void)?

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let fraction = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        onProgress(min(max(fraction, 0), 1))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        onFinish?(.success(location))
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        if let error {
            onFinish?(.failure(error))
        }
    }
}
