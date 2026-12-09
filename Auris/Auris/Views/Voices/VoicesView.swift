import AVFoundation
import Combine
import SwiftUI

struct VoicesView: View {
    @EnvironmentObject var dataStore: DataStore
    @EnvironmentObject var ttsEngine: TTSEngine

    @StateObject private var preview = VoicePreviewPlayer()

    private let columns = [GridItem(.adaptive(minimum: 260), spacing: AurisSpacing.md)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                heading

                if !ttsEngine.isModelInstalled {
                    modelNotice
                }

                ForEach(KokoroVoice.Accent.allCases, id: \.self) { accent in
                    VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                        Text(accent.rawValue)
                            .font(AurisFonts.headingSerif)
                            .tracking(AurisFonts.headingSerifTracking)
                            .foregroundStyle(AurisColors.textPrimary)

                        LazyVGrid(columns: columns, spacing: AurisSpacing.md) {
                            ForEach(KokoroVoice.all.filter { $0.accent == accent }) { voice in
                                voiceCard(voice)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, AurisSpacing.xl)
        }
        .background(AurisColors.background)
        .onDisappear { preview.stop() }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.xs) {
            Text("Voices")
                .font(AurisFonts.displayTitle)
                .tracking(AurisFonts.displayTitleTracking)
                .foregroundStyle(AurisColors.textPrimary)

            Text("Pick the narrator for your audiobooks. Preview a voice, then set it as your default.")
                .font(AurisFonts.caption)
                .foregroundStyle(AurisColors.textSecondary)
        }
    }

    private var modelNotice: some View {
        HStack(spacing: AurisSpacing.sm) {
            Image(systemName: "arrow.down.circle")
                .foregroundStyle(AurisColors.accent)
            Text("Download the voice model in Settings to preview voices.")
                .font(AurisFonts.caption)
                .foregroundStyle(AurisColors.textSecondary)
        }
        .padding(AurisSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AurisColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).stroke(AurisColors.border)
        }
    }

    private func voiceCard(_ voice: KokoroVoice) -> some View {
        let isDefault = dataStore.settings.voiceID == voice.id

        return VStack(alignment: .leading, spacing: AurisSpacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(voice.name)
                        .font(AurisFonts.bodyBold)
                        .foregroundStyle(AurisColors.textPrimary)
                    Text(voice.subtitle)
                        .font(AurisFonts.small)
                        .foregroundStyle(AurisColors.textSecondary)
                }

                Spacer()

                if isDefault {
                    Label("Default", systemImage: "checkmark.circle.fill")
                        .font(AurisFonts.small)
                        .foregroundStyle(AurisColors.accent)
                }
            }

            HStack(spacing: AurisSpacing.sm) {
                Button {
                    preview.toggle(voiceID: voice.id)
                } label: {
                    HStack(spacing: 6) {
                        if preview.loadingVoiceID == voice.id {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: preview.playingVoiceID == voice.id ? "stop.fill" : "play.fill")
                        }
                        Text(preview.playingVoiceID == voice.id ? "Stop" : "Preview")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!ttsEngine.isModelInstalled)
                .accessibilityLabel("Preview \(voice.name)")

                if !isDefault {
                    Button("Use as Default") {
                        setDefault(voice)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(AurisColors.accent)
                }
            }
        }
        .padding(AurisSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AurisColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(isDefault ? AurisColors.accent : AurisColors.border, lineWidth: isDefault ? 1.5 : 1)
        }
    }

    private func setDefault(_ voice: KokoroVoice) {
        let current = dataStore.settings
        dataStore.updateSettings(
            AppSettings(
                defaultBindingColor: current.defaultBindingColor,
                modelVersion: current.modelVersion,
                readingFontSizePreference: current.readingFontSizePreference,
                openAtLoginEnabled: current.openAtLoginEnabled,
                voiceID: voice.id
            )
        )
    }
}

/// Plays short voice samples, generating and caching them on first use.
@MainActor
private final class VoicePreviewPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var loadingVoiceID: String?
    @Published private(set) var playingVoiceID: String?

    private var player: AVAudioPlayer?
    private var loadTask: Task<Void, Never>?

    func toggle(voiceID: String) {
        if playingVoiceID == voiceID || loadingVoiceID == voiceID {
            stop()
            return
        }

        stop()
        loadingVoiceID = voiceID
        loadTask = Task { [weak self] in
            do {
                let url = try await TTSEngine.shared.previewURL(for: voiceID)
                guard let self, !Task.isCancelled else { return }
                let player = try AVAudioPlayer(contentsOf: url)
                player.delegate = self
                self.player = player
                self.loadingVoiceID = nil
                self.playingVoiceID = voiceID
                player.play()
            } catch {
                self?.loadingVoiceID = nil
                if !(error is CancellationError) {
                    ToastManager.shared.showToast(message: "Preview failed: \(error.localizedDescription)", style: .error)
                }
            }
        }
    }

    func stop() {
        loadTask?.cancel()
        loadTask = nil
        player?.stop()
        player = nil
        loadingVoiceID = nil
        playingVoiceID = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.playingVoiceID = nil
            self.player = nil
        }
    }
}
