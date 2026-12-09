import AppKit
import Combine
import SwiftUI

@MainActor
final class AppRouter: ObservableObject {
    @Published var selectedRoute: AppRoute = .library
    @Published private(set) var lastActiveReaderID = UUID()

    func openActiveReader(audiobookID: UUID? = nil) {
        if let audiobookID {
            lastActiveReaderID = audiobookID
        }
        selectedRoute = .activeReader(audiobookID: lastActiveReaderID)
    }
}

enum AppRoute: Hashable {
    case library
    case newProject
    case activeReader(audiobookID: UUID)
    case voices
}

struct AppShell: View {
    private let minimumWindowWidth: CGFloat = 1120
    private let minimumWindowHeight: CGFloat = 700

    @StateObject private var router = AppRouter()
    @EnvironmentObject var dataStore: DataStore
    @EnvironmentObject var alertManager: AlertManager
    @ObservedObject private var generationQueue = GenerationQueue.shared
    @State private var showResumePrompt = false
    @StateObject private var toastManager = ToastManager.shared
    @AppStorage("auris.darkModeEnabled") private var darkModeEnabled = false
    @State private var showSettingsSheet = false
    @State private var hasAppliedSavedWindowFrame = false

    @AppStorage("auris.window.width") private var windowWidth = 1200.0
    @AppStorage("auris.window.height") private var windowHeight = 800.0
    @AppStorage("auris.window.originX") private var windowOriginX = 120.0
    @AppStorage("auris.window.originY") private var windowOriginY = 120.0

    var body: some View {
        NavigationSplitView {
            SidebarView(
                router: router,
                onSettingsTap: {
                    showSettingsSheet = true
                },
                onSupportTap: openSupport
            )
            .frame(width: 256)
            .navigationSplitViewColumnWidth(min: 256, ideal: 256, max: 256)
        } detail: {
            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AurisColors.background)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    MiniPlayerView(hiddenForBookID: readerBookID) { bookID in
                        router.openActiveReader(audiobookID: bookID)
                    }
                }
                .overlay(alignment: .top) {
                    if let toast = toastManager.currentToast {
                        ToastView(toast: toast, onDismiss: {
                            toastManager.dismiss()
                        })
                        .padding(.top, AurisSpacing.md)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(100)
                    }
                }
        }
        .frame(minWidth: minimumWindowWidth, minHeight: minimumWindowHeight)
        .toolbar {
            ToolbarItem(placement: .principal) {
                BackgroundActivityIndicator()
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    darkModeEnabled.toggle()
                } label: {
                    Image(systemName: darkModeEnabled ? "sun.max.fill" : "moon.fill")
                }
                .help("Toggle dark mode")
            }
        }
        .background(
            WindowFramePersistenceView(
                onWindowReady: applySavedWindowFrameIfNeeded,
                onFrameChanged: persistWindowFrame
            )
        )
        .overlay(alignment: .topLeading) {
            HStack {
                Button("Open Settings") {
                    showSettingsSheet = true
                }
                .keyboardShortcut(",", modifiers: .command)
                
                Button("New Project") {
                    router.selectedRoute = .newProject
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            .opacity(0.0001)
            .frame(width: 1, height: 1)
            .accessibilityHidden(true)
        }
        .sheet(isPresented: $showSettingsSheet) {
            settingsSheet
        }
        .alert(item: $alertManager.activeAlert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("OK")) {
                    alert.onDismiss?()
                }
            )
        }
        .alert("Resume Audio Generation?", isPresented: $showResumePrompt) {
            Button("Resume") { generationQueue.resumeInterrupted() }
            Button("Discard", role: .destructive) { generationQueue.discardInterrupted() }
        } message: {
            Text("Auris quit while \(generationQueue.interruptedJobs.count) chapter(s) were still being generated. Chapters that finished are kept.")
        }
        .onAppear {
            applyAppearance()
            if !generationQueue.interruptedJobs.isEmpty { showResumePrompt = true }
        }
        .onChange(of: darkModeEnabled) { _, _ in
            applyAppearance()
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch router.selectedRoute {
        case .library:
            LibraryView(
                onSelectNewProject: {
                    router.selectedRoute = .newProject
                },
                onSelectBook: { book in
                    router.openActiveReader(audiobookID: book.id)
                }
            )
        case .newProject:
            NewProjectView(
                onCancel: {
                    router.selectedRoute = .library
                },
                onCreated: { book in
                    router.openActiveReader(audiobookID: book.id)
                }
            )
        case .activeReader(let audiobookID):
            if let book = dataStore.audiobooks.first(where: { $0.id == audiobookID }) {
                ActiveReaderView(audiobook: book)
            } else {
                RoutePlaceholderView(
                    title: "Active Reader",
                    subtitle: "This audiobook is no longer in your library."
                )
            }
        case .voices:
            VoicesView()
        }
    }

    /// The book whose full reader is on screen; the mini player hides itself there.
    private var readerBookID: UUID? {
        if case .activeReader(let id) = router.selectedRoute { return id }
        return nil
    }

    private var settingsSheet: some View {
        SettingsView(onDone: {
            showSettingsSheet = false
        })
        .frame(width: 1036, height: 634)
    }

    private func openSupport() {
        guard let url = URL(string: "https://github.com") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func applySavedWindowFrameIfNeeded(window: NSWindow) {
        guard !hasAppliedSavedWindowFrame else { return }
        hasAppliedSavedWindowFrame = true

        let size = NSSize(
            width: max(windowWidth, minimumWindowWidth),
            height: max(windowHeight, minimumWindowHeight)
        )
        let origin = NSPoint(x: windowOriginX, y: windowOriginY)
        let frame = NSRect(origin: origin, size: size)
        window.setFrame(frame, display: true)
    }

    private func persistWindowFrame(_ frame: NSRect) {
        windowWidth = frame.width
        windowHeight = frame.height
        windowOriginX = frame.origin.x
        windowOriginY = frame.origin.y
    }

    private func applyAppearance() {
        NSApp.appearance = darkModeEnabled ? NSAppearance(named: .darkAqua) : NSAppearance(named: .aqua)
    }
}

private struct RoutePlaceholderView: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.md) {
            Text(title)
                .font(AurisFonts.displayTitle)
                .tracking(AurisFonts.displayTitleTracking)
                .foregroundStyle(AurisColors.textPrimary)

            Text(subtitle)
                .font(AurisFonts.body)
                .foregroundStyle(AurisColors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(AurisSpacing.xl)
    }
}

private struct WindowFramePersistenceView: NSViewRepresentable {
    let onWindowReady: (NSWindow) -> Void
    let onFrameChanged: (NSRect) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)

        DispatchQueue.main.async {
            guard let window = view.window else { return }
            onWindowReady(window)
            context.coordinator.observe(window: window, onFrameChanged: onFrameChanged)
        }

        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.stopObserving()
    }

    final class Coordinator {
        private var observers: [NSObjectProtocol] = []

        func observe(window: NSWindow, onFrameChanged: @escaping (NSRect) -> Void) {
            stopObserving()

            let center = NotificationCenter.default
            let resizeObserver = center.addObserver(
                forName: NSWindow.didResizeNotification,
                object: window,
                queue: .main
            ) { _ in
                onFrameChanged(window.frame)
            }

            let moveObserver = center.addObserver(
                forName: NSWindow.didMoveNotification,
                object: window,
                queue: .main
            ) { _ in
                onFrameChanged(window.frame)
            }

            observers = [resizeObserver, moveObserver]
            onFrameChanged(window.frame)
        }

        func stopObserving() {
            let center = NotificationCenter.default
            observers.forEach { center.removeObserver($0) }
            observers.removeAll()
        }

        deinit {
            stopObserving()
        }
    }
}
