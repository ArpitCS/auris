import SwiftUI

/// Toolbar pill that summarises background work (model download/load, audio generation).
/// Renders nothing when idle; click it for a per-task breakdown.
struct BackgroundActivityIndicator: View {
    @ObservedObject private var tts = TTSEngine.shared
    @ObservedObject private var queue = GenerationQueue.shared
    @State private var showDetails = false

    private struct Activity: Identifiable {
        let id: String
        let title: String
        let detail: String
        let fraction: Double?   // nil = indeterminate
    }

    private var activities: [Activity] {
        var items: [Activity] = []

        if let fraction = tts.downloadFraction {
            items.append(Activity(
                id: "download", title: "Downloading voice model",
                detail: "\(Int(fraction * 100))%", fraction: fraction
            ))
        } else if tts.modelState == .loading {
            items.append(Activity(id: "load", title: "Loading voice model", detail: "Preparing…", fraction: nil))
        }

        let active = queue.queue.filter { $0.status == .pending || $0.status == .generating }
        if !active.isEmpty {
            let finished = queue.queue.filter { $0.status == .completed }.count
            let total = finished + active.count
            let current = queue.queue.first { $0.status == .generating }?.progress ?? 0
            let fraction = (Double(finished) + current) / Double(max(total, 1))
            items.append(Activity(
                id: "generation", title: "Generating audio",
                detail: "Chapter \(min(finished + 1, total)) of \(total) \u{2022} \(Int(fraction * 100))%",
                fraction: fraction
            ))
        }
        return items
    }

    var body: some View {
        let items = activities
        if let primary = items.first {
            Button { showDetails.toggle() } label: {
                HStack(spacing: 8) {
                    ring(fraction: items.count == 1 ? primary.fraction : nil)
                    Text(items.count == 1 ? "\(primary.title) \u{2022} \(primary.detail)" : "\(items.count) tasks running")
                        .font(AurisFonts.small)
                        .foregroundStyle(AurisColors.textPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .transition(.opacity)
            .popover(isPresented: $showDetails, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: AurisSpacing.md) {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.title).font(AurisFonts.bodyBold)
                                Spacer()
                                Text(item.detail).font(AurisFonts.small).foregroundStyle(AurisColors.textSecondary)
                            }
                            if let fraction = item.fraction {
                                ProgressView(value: fraction).tint(AurisColors.accent)
                            } else {
                                ProgressView().progressViewStyle(.linear).tint(AurisColors.accent)
                            }
                        }
                    }
                    if queue.isGenerating {
                        Button("Cancel Generation", role: .destructive) { queue.cancelAll() }
                            .controlSize(.small)
                    }
                }
                .padding(AurisSpacing.md)
                .frame(width: 300)
            }
            .accessibilityLabel("Background activity")
        }
    }

    @ViewBuilder
    private func ring(fraction: Double?) -> some View {
        ZStack {
            if let fraction {
                Circle().stroke(AurisColors.borderStrong, lineWidth: 2)
                Circle().trim(from: 0, to: max(fraction, 0.03))
                    .stroke(AurisColors.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            } else {
                ProgressView().controlSize(.small).scaleEffect(0.6)
            }
        }
        .frame(width: 14, height: 14)
    }
}
