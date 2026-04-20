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
            VStack(spacing: AurisSpacing.sm) {
                ProgressView(value: progress, total: 1)
                    .progressViewStyle(.linear)
                    .tint(AurisColors.accent)
                    .frame(maxWidth: 300)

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
            try await ModelDownloadService.shared.downloadModel(to: modelsDirectory()) { fraction in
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
            errorMessage = ModelDownloadService.shared.displayMessage(for: error)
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
