import AVFoundation
import SwiftUI

struct VoiceLabView: View {
    @EnvironmentObject var dataStore: DataStore

    @State private var recorder: AVAudioRecorder?
    @State private var meteringTimer: Timer?
    @State private var waveformLevels: [CGFloat] = Array(repeating: 0.14, count: 30)
    @State private var isRecording = false
    @State private var pulseAnimation = false

    @State private var previewPlayer: AVAudioPlayer?
    @State private var previewTimer: Timer?
    @State private var playingProfileID: UUID?
    @State private var previewCurrentTime: TimeInterval = 0
    @State private var previewDuration: TimeInterval = 0

    @State private var activeProfileID: UUID?
    @State private var selectedScriptIndex = 0

    @State private var showNameSheet = false
    @State private var profileNameDraft = ""
    @State private var pendingRecordingURL: URL?
    @State private var showMicrophoneAlert = false
    @State private var microphoneAlertMessage = ""

    private let scriptPassages: [String] = [
        "In the quiet between pages, language becomes architecture. Each phrase should be spoken with patience, allowing the listener to hear intention, rhythm, and breath.",
        "Read this paragraph as if guiding a scholar through an old library: warm tone, steady pacing, clear articulation, and subtle pauses where ideas naturally unfold.",
        "A calibrated voice is both precise and human. Keep your volume even, avoid rushing, and let consonants land cleanly while preserving a natural cadence.",
        "This sample is designed to capture resonance across vowels and dynamics across sentence lengths. Maintain consistency from first line to last line."
    ]

    var body: some View {
        GeometryReader { proxy in
            let horizontalPadding: CGFloat = proxy.size.width < 1080 ? 20 : 28
            let topColumnsStacking = proxy.size.width < 960
            let contentWidth = max(0, proxy.size.width - (horizontalPadding * 2))

            ScrollView {
                VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                    headingSection
                    topSection(stacksVertically: topColumnsStacking, contentWidth: contentWidth)
                    voiceVaultSection
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.top, AurisSpacing.xl)
                .padding(.bottom, AurisSpacing.xl)
            }
        }
        .background(AurisColors.background)
        .onAppear {
            pulseAnimation = true
            if activeProfileID == nil {
                activeProfileID = dataStore.settings.defaultVoiceProfileID ?? dataStore.voiceProfiles.first?.id
            }
        }
        .onDisappear {
            stopRecordingAndCleanup()
            stopPreviewPlayback()
        }
        .sheet(isPresented: $showNameSheet) {
            nameProfileSheet
        }
        .alert("Microphone Access", isPresented: $showMicrophoneAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(microphoneAlertMessage)
        }
    }

    private var headingSection: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.xs) {
            Text("Voice Lab")
                .font(AurisFonts.displayTitle)
                .tracking(AurisFonts.displayTitleTracking)
                .foregroundStyle(AurisColors.textPrimary)

            Text("Read the provided passage clearly and naturally. Aim for 10-30 seconds of un-interrupted speech to calibrate your acoustic profile.")
                .font(AurisFonts.caption)
                .foregroundStyle(AurisColors.textSecondary)
        }
    }

    @ViewBuilder
    private func topSection(stacksVertically: Bool, contentWidth: CGFloat) -> some View {
        Group {
            if stacksVertically {
                VStack(spacing: AurisSpacing.lg) {
                    recordingPanel
                    scriptPanel
                }
            } else {
                let spacing = AurisSpacing.lg
                let availableWidth = max(0, contentWidth - spacing)
                let leftWidth = max(560, availableWidth * 0.60)
                let rightWidth = max(320, availableWidth * 0.40)

                HStack(alignment: .top, spacing: AurisSpacing.lg) {
                    recordingPanel
                        .frame(width: leftWidth)

                    scriptPanel
                        .frame(width: rightWidth)
                }
            }
        }
    }

    private var recordingPanel: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.md) {
            HStack(spacing: AurisSpacing.sm) {
                Image(systemName: "mic.fill")
                    .foregroundStyle(AurisColors.accent)
                Text("Voice Capture")
                    .font(AurisFonts.headingSerif)
                    .tracking(AurisFonts.headingSerifTracking)
                    .foregroundStyle(AurisColors.textPrimary)
            }

            Spacer(minLength: AurisSpacing.xs)

            VStack(spacing: AurisSpacing.md) {
                ZStack {
                    RadialGradient(
                        colors: [
                            Color(hex: "#7F1D1D").opacity(0.10),
                            Color(hex: "#7F1D1D").opacity(0.0)
                        ],
                        center: .center,
                        startRadius: 12,
                        endRadius: 120
                    )
                    .frame(width: 220, height: 220)

                    PulseRing(
                        isAnimating: pulseAnimation && !isRecording,
                        baseColor: Color(hex: "#7F1D1D")
                    )

                    PulseRing(
                        isAnimating: pulseAnimation && !isRecording,
                        baseColor: Color(hex: "#7F1D1D"),
                        delay: 0.6
                    )

                    Button {
                        toggleRecording()
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 48)
                                .fill(isRecording ? AurisColors.destructive : AurisColors.accent)

                            if isRecording {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.white.opacity(0.96))
                                    .frame(width: 28, height: 28)
                            } else {
                                Image(systemName: "mic.fill")
                                    .font(.system(size: 32, weight: .semibold))
                                    .foregroundStyle(Color.white)
                            }
                        }
                        .frame(width: 96, height: 96)
                        .shadow(color: Color.black.opacity(0.18), radius: 24, x: 0, y: 10)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isRecording ? "Stop recording" : "Start recording")
                }

                VStack(spacing: AurisSpacing.xs) {
                    Text(isRecording ? "Tap to stop" : "Tap to record")
                        .font(AurisFonts.bodyBold)
                        .foregroundStyle(AurisColors.textPrimary)

                    Text("Read for 20-30 seconds for best voice calibration")
                        .font(AurisFonts.caption)
                        .foregroundStyle(AurisColors.textSecondary)
                }

                WaveformPreview(levels: waveformLevels, tint: AurisColors.accent)
                    .frame(height: 58)
                    .padding(.horizontal, AurisSpacing.md)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AurisSpacing.md)
        }
        .padding(AurisSpacing.lg)
        .frame(minHeight: 360)
        .background(AurisColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(AurisColors.border)
        }
        .aurisShadow(AurisShadows.cardShadow)
    }

    private var scriptPanel: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.md) {
            HStack(spacing: AurisSpacing.sm) {
                Image(systemName: "doc.text")
                    .foregroundStyle(AurisColors.accent)
                Text("Script")
                    .font(AurisFonts.headingSerif)
                    .tracking(AurisFonts.headingSerifTracking)
                    .foregroundStyle(AurisColors.textPrimary)
            }

            ScrollView {
                Text(scriptPassages[selectedScriptIndex])
                    .font(AurisFonts.serif(size: 18))
                    .foregroundStyle(AurisColors.textPrimary)
                    .lineSpacing(7)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, AurisSpacing.xs)
            }
            .frame(minHeight: 200, maxHeight: 250)

            Spacer(minLength: 0)

            HStack(spacing: AurisSpacing.sm) {
                Button {
                    selectedScriptIndex = (selectedScriptIndex + 1) % scriptPassages.count
                } label: {
                    Text("New Script")
                        .font(AurisFonts.caption)
                        .foregroundStyle(AurisColors.textPrimary)
                        .padding(.horizontal, AurisSpacing.md)
                        .padding(.vertical, AurisSpacing.sm)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(AurisColors.backgroundSecondary)
                        .clipShape(Capsule())
                        .overlay {
                            Capsule().stroke(AurisColors.border)
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    useActiveProfileAsDefault()
                } label: {
                    Text(primaryScriptButtonTitle)
                        .font(AurisFonts.bodyBold)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, AurisSpacing.md)
                        .padding(.vertical, AurisSpacing.sm)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(primaryScriptButtonBackground)
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(activeProfileID == nil)
                .opacity(activeProfileID == nil ? 0.6 : 1)
            }
        }
        .padding(AurisSpacing.lg)
        .frame(minHeight: 360)
        .background(AurisColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(AurisColors.border)
        }
        .aurisShadow(AurisShadows.cardShadow)
    }

    private var voiceVaultSection: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.md) {
            HStack(alignment: .bottom) {
                Text("Voice Vault")
                    .font(AurisFonts.displayTitle)
                    .tracking(AurisFonts.displayTitleTracking)
                    .foregroundStyle(AurisColors.textPrimary)

                Spacer()

                Text("\(dataStore.voiceProfiles.count) Saved Profiles")
                    .font(AurisFonts.caption)
                    .foregroundStyle(AurisColors.textSecondary)
            }

            if dataStore.voiceProfiles.isEmpty {
                VStack(alignment: .leading, spacing: AurisSpacing.sm) {
                    Text("No profiles yet")
                        .font(AurisFonts.bodyBold)
                        .foregroundStyle(AurisColors.textPrimary)
                    Text("Record your first profile in the Voice Capture section above so you can use it in your books.")
                        .font(AurisFonts.caption)
                        .foregroundStyle(AurisColors.textSecondary)
                }
                .padding(AurisSpacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AurisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(AurisColors.border)
                }
            } else {
                LazyVStack(spacing: AurisSpacing.sm) {
                    ForEach(dataStore.voiceProfiles.sorted(by: { $0.createdAt > $1.createdAt })) { profile in
                        profileRow(profile)
                    }
                }
            }
        }
    }

    private func profileRow(_ profile: VoiceProfile) -> some View {
        let isActive = activeProfileID == profile.id
        let isDefault = dataStore.settings.defaultVoiceProfileID == profile.id
        let isPlayingThis = playingProfileID == profile.id

        return VStack(spacing: AurisSpacing.sm) {
            HStack(alignment: .center, spacing: AurisSpacing.md) {
                Button {
                    togglePreviewPlayback(for: profile)
                } label: {
                    Image(systemName: isPlayingThis ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 40, height: 40)
                        .background(AurisColors.backgroundSecondary)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(AurisColors.accent)
                .accessibilityLabel(isPlayingThis ? "Pause preview" : "Play preview")

                VStack(alignment: .leading, spacing: 3) {
                    Text(profile.name)
                        .font(AurisFonts.bodyBold)
                        .foregroundStyle(AurisColors.textPrimary)

                    Text(profile.createdAt, formatter: Self.profileDateFormatter)
                        .font(AurisFonts.small)
                        .foregroundStyle(AurisColors.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: AurisSpacing.sm) {
                    Button {
                        activeProfileID = profile.id
                        setDefaultProfile(profile.id)
                    } label: {
                        Text(isDefault ? "Default" : "Set as Default")
                            .font(AurisFonts.small)
                            .padding(.horizontal, AurisSpacing.sm)
                            .padding(.vertical, 6)
                            .background(AurisColors.backgroundSecondary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(AurisColors.textPrimary)

                    Button {
                        deleteProfile(profile)
                    } label: {
                        Text("Delete")
                            .font(AurisFonts.small)
                            .padding(.horizontal, AurisSpacing.sm)
                            .padding(.vertical, 6)
                            .background(AurisColors.backgroundSecondary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(AurisColors.destructive)
                }
            }

            HStack(spacing: AurisSpacing.sm) {
                Slider(
                    value: Binding(
                        get: { playbackSliderValue(for: profile) },
                        set: { seekPreview(to: $0, for: profile) }
                    ),
                    in: 0...max(sliderDuration(for: profile), 0.1)
                )

                Text(timeLabel(for: profile))
                    .font(AurisFonts.small)
                    .foregroundStyle(AurisColors.textSecondary)
                    .frame(width: 88, alignment: .trailing)
            }
        }
        .padding(AurisSpacing.md)
        .background(AurisColors.surface)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(isActive ? AurisColors.accent : .clear)
                .frame(width: 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(isActive ? AurisColors.accent.opacity(0.55) : AurisColors.border)
        }
    }

    private var primaryScriptButtonTitle: String {
        guard let activeProfileID else {
            return "Save Profile"
        }
        return dataStore.settings.defaultVoiceProfileID == activeProfileID ? "Voice In Use" : "Use This Voice"
    }

    private var primaryScriptButtonBackground: Color {
        guard let activeProfileID else {
            return AurisColors.accent
        }
        return dataStore.settings.defaultVoiceProfileID == activeProfileID ? AurisColors.accentLight : AurisColors.accent
    }

    private var nameProfileSheet: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.md) {
            Text("Save Voice Profile")
                .font(AurisFonts.headingSerif)
                .tracking(AurisFonts.headingSerifTracking)
                .foregroundStyle(AurisColors.textPrimary)

            Text("Give your recording a memorable name so you can reuse it in projects.")
                .font(AurisFonts.caption)
                .foregroundStyle(AurisColors.textSecondary)

            TextField("Profile Name", text: $profileNameDraft)
                .textFieldStyle(.roundedBorder)
                .font(AurisFonts.body)

            HStack {
                Spacer()

                Button("Cancel") {
                    discardPendingRecording()
                }

                Button("Save") {
                    finalizeVoiceProfileSave()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(profileNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(AurisSpacing.lg)
        .frame(width: 420)
        .background(AurisColors.background)
    }

    private func toggleRecording() {
        if isRecording {
            finishRecordingAndPromptForName()
            return
        }

        if recorder == nil {
            requestMicrophoneAndStartRecordingIfAllowed()
        } else {
            startRecording()
        }
    }

    private func requestMicrophoneAndStartRecordingIfAllowed() {
        #if os(macOS)
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            startRecording()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async {
                    if granted {
                        startRecording()
                    } else {
                        microphoneAlertMessage = "Microphone permission was denied. Enable microphone access in System Settings to record a voice profile."
                        showMicrophoneAlert = true
                    }
                }
            }
        default:
            microphoneAlertMessage = "Microphone access is currently unavailable. Please check app permissions in System Settings and try again."
            showMicrophoneAlert = true
        }
        #else
        startRecording()
        #endif
    }

    private func startRecording() {
        do {
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("auris-voice-\(UUID().uuidString)")
                .appendingPathExtension("m4a")

            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]

            let audioRecorder = try AVAudioRecorder(url: tempURL, settings: settings)
            audioRecorder.isMeteringEnabled = true
            audioRecorder.prepareToRecord()
            guard audioRecorder.record() else {
                microphoneAlertMessage = "Recording could not be started. Please verify microphone access and try again."
                showMicrophoneAlert = true
                return
            }

            recorder = audioRecorder
            isRecording = true
            beginMeteringLoop()
        } catch {
            microphoneAlertMessage = "Recording failed to start. Please verify microphone access and try again."
            showMicrophoneAlert = true
            stopRecordingAndCleanup()
        }
    }

    private func finishRecordingAndPromptForName() {
        guard let recorder else {
            stopRecordingAndCleanup()
            return
        }

        recorder.stop()
        let url = recorder.url

        meteringTimer?.invalidate()
        meteringTimer = nil
        self.recorder = nil
        isRecording = false

        pendingRecordingURL = url
        profileNameDraft = defaultProfileName()
        showNameSheet = true

        waveformLevels = Array(repeating: 0.14, count: 30)
    }

    private func stopRecordingAndCleanup() {
        recorder?.stop()
        recorder = nil
        isRecording = false

        meteringTimer?.invalidate()
        meteringTimer = nil
        waveformLevels = Array(repeating: 0.14, count: 30)
    }

    private func beginMeteringLoop() {
        meteringTimer?.invalidate()
        meteringTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            guard let recorder, recorder.isRecording else { return }
            recorder.updateMeters()
            let power = recorder.averagePower(forChannel: 0)
            let normalized = normalizedPower(power)
            pushWaveformLevel(normalized)
        }
    }

    private func normalizedPower(_ db: Float) -> CGFloat {
        let minDb: Float = -60
        if db < minDb { return 0.08 }

        let adjusted = (db - minDb) / abs(minDb)
        return max(0.1, CGFloat(adjusted))
    }

    private func pushWaveformLevel(_ value: CGFloat) {
        if waveformLevels.count >= 30 {
            waveformLevels.removeFirst()
        }
        waveformLevels.append(value)
    }

    private func defaultProfileName() -> String {
        "Voice \(dataStore.voiceProfiles.count + 1)"
    }

    private func finalizeVoiceProfileSave() {
        guard let pendingRecordingURL else {
            showNameSheet = false
            return
        }

        let cleaned = profileNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            return
        }

        do {
            let directory = dataStore.voiceProfilesDirectory()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            let safeName = cleaned
                .lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .joined(separator: "-")
            let basename = safeName.isEmpty ? "voice" : safeName

            let destinationURL = directory
                .appendingPathComponent("\(basename)-\(UUID().uuidString.prefix(6))")
                .appendingPathExtension("m4a")

            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }

            try FileManager.default.moveItem(at: pendingRecordingURL, to: destinationURL)

            let duration = (try? AVAudioPlayer(contentsOf: destinationURL).duration) ?? 0
            let profile = VoiceProfile(
                id: UUID(),
                name: cleaned,
                referenceAudioURL: destinationURL,
                createdAt: Date(),
                durationSeconds: duration
            )

            dataStore.addVoiceProfile(profile)
            activeProfileID = profile.id
            showNameSheet = false
            self.pendingRecordingURL = nil
        } catch {
            discardPendingRecording()
        }
    }

    private func discardPendingRecording() {
        if let pendingRecordingURL {
            try? FileManager.default.removeItem(at: pendingRecordingURL)
        }
        pendingRecordingURL = nil
        showNameSheet = false
    }

    private func togglePreviewPlayback(for profile: VoiceProfile) {
        if playingProfileID == profile.id {
            if previewPlayer?.isPlaying == true {
                previewPlayer?.pause()
            } else {
                previewPlayer?.play()
            }
            return
        }

        do {
            stopPreviewPlayback()
            let player = try AVAudioPlayer(contentsOf: profile.referenceAudioURL)
            player.prepareToPlay()
            previewPlayer = player
            playingProfileID = profile.id
            previewDuration = player.duration
            previewCurrentTime = 0
            activeProfileID = profile.id
            player.play()
            beginPreviewTimer()
        } catch {
            stopPreviewPlayback()
        }
    }

    private func beginPreviewTimer() {
        previewTimer?.invalidate()
        previewTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            guard let player = previewPlayer, let playingProfileID else { return }

            previewCurrentTime = player.currentTime
            previewDuration = player.duration

            if !player.isPlaying && player.currentTime >= player.duration {
                self.playingProfileID = nil
                self.previewCurrentTime = 0
                self.previewDuration = 0
                self.previewPlayer = nil
                self.previewTimer?.invalidate()
                self.previewTimer = nil
            } else {
                self.playingProfileID = playingProfileID
            }
        }
    }

    private func stopPreviewPlayback() {
        previewPlayer?.stop()
        previewPlayer = nil
        previewTimer?.invalidate()
        previewTimer = nil
        playingProfileID = nil
        previewCurrentTime = 0
        previewDuration = 0
    }

    private func seekPreview(to time: Double, for profile: VoiceProfile) {
        guard playingProfileID == profile.id, let previewPlayer else {
            return
        }

        previewPlayer.currentTime = min(max(time, 0), previewPlayer.duration)
        previewCurrentTime = previewPlayer.currentTime
    }

    private func playbackSliderValue(for profile: VoiceProfile) -> Double {
        if playingProfileID == profile.id {
            return previewCurrentTime
        }
        return 0
    }

    private func sliderDuration(for profile: VoiceProfile) -> Double {
        if playingProfileID == profile.id {
            return max(previewDuration, profile.durationSeconds)
        }
        return max(profile.durationSeconds, 0.1)
    }

    private func timeLabel(for profile: VoiceProfile) -> String {
        let elapsed: TimeInterval = playingProfileID == profile.id ? previewCurrentTime : 0
        let total = sliderDuration(for: profile)
        return "\(formatTime(elapsed)) / \(formatTime(total))"
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let value = max(Int(seconds.rounded()), 0)
        return String(format: "%02d:%02d", value / 60, value % 60)
    }

    private func useActiveProfileAsDefault() {
        guard let activeProfileID else {
            return
        }
        setDefaultProfile(activeProfileID)
    }

    private func setDefaultProfile(_ profileID: UUID) {
        let updated = AppSettings(
            defaultVoiceProfileID: profileID,
            defaultBindingColor: dataStore.settings.defaultBindingColor,
            modelIsDownloaded: dataStore.settings.modelIsDownloaded,
            modelVersion: dataStore.settings.modelVersion,
            readingFontSizePreference: dataStore.settings.readingFontSizePreference,
            openAtLoginEnabled: dataStore.settings.openAtLoginEnabled
        )
        dataStore.updateSettings(updated)
    }

    private func deleteProfile(_ profile: VoiceProfile) {
        if playingProfileID == profile.id {
            stopPreviewPlayback()
        }

        dataStore.deleteVoiceProfile(id: profile.id)
        try? FileManager.default.removeItem(at: profile.referenceAudioURL)

        if activeProfileID == profile.id {
            activeProfileID = dataStore.settings.defaultVoiceProfileID ?? dataStore.voiceProfiles.first?.id
        }
    }

    private static let profileDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}

private struct PulseRing: View {
    let isAnimating: Bool
    let baseColor: Color
    var delay: Double = 0

    @State private var animate = false

    var body: some View {
        Circle()
            .stroke(baseColor.opacity(0.35), lineWidth: 2)
            .frame(width: 96, height: 96)
            .scaleEffect(animate ? 1.9 : 1.0)
            .opacity(animate ? 0.0 : 0.65)
            .onAppear {
                guard isAnimating else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    animate = true
                }
            }
            .onChange(of: isAnimating) { _, newValue in
                if !newValue {
                    animate = false
                } else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        animate = true
                    }
                }
            }
            .animation(
                .easeOut(duration: 1.8).repeatForever(autoreverses: false),
                value: animate
            )
    }
}

private struct WaveformPreview: View {
    let levels: [CGFloat]
    let tint: Color

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                RoundedRectangle(cornerRadius: 2)
                    .fill(tint.opacity(0.72))
                    .frame(width: 4, height: max(8, level * 44))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AurisSpacing.sm)
        .background(AurisColors.backgroundSecondary.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(AurisColors.border)
        }
    }
}
