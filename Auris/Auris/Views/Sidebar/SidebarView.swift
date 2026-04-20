import SwiftUI
import Combine

struct SidebarView: View {
    @ObservedObject var router: AppRouter
    var onSettingsTap: () -> Void
    var onSupportTap: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: AurisSpacing.lg) {
                VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                    Text("Auris")
                        .font(AurisFonts.brandTitle)
                        .foregroundStyle(AurisColors.accent)

                    Text("The Scholarly Atelier")
                        .font(AurisFonts.small)
                        .foregroundStyle(AurisColors.textSecondary)
                }

                navigationLinks
            }
            .padding(.top, AurisSpacing.lg)
            .padding(.horizontal, AurisSpacing.md)

            Spacer(minLength: AurisSpacing.md)

            Rectangle()
                .fill(AurisColors.borderStrong)
                .frame(height: 1)
                .padding(.horizontal, AurisSpacing.md)

            VStack(alignment: .leading, spacing: AurisSpacing.xs) {
                SidebarLinkRow(
                    title: "Settings",
                    systemImage: "gear",
                    isActive: isSettingsActive,
                    action: onSettingsTap
                )

                SidebarLinkRow(
                    title: "Support",
                    systemImage: "questionmark.circle",
                    isActive: false,
                    action: onSupportTap
                )
            }
            .padding(.horizontal, AurisSpacing.md)
            .padding(.vertical, AurisSpacing.md)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AurisColors.backgroundSecondary)
    }

    private var navigationLinks: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.xs) {
            SidebarLinkRow(
                title: "Library",
                systemImage: "book",
                isActive: isLibraryActive,
                action: { router.selectedRoute = .library }
            )

            SidebarLinkRow(
                title: "New Project",
                systemImage: "plus.circle",
                isActive: isNewProjectActive,
                action: { router.selectedRoute = .newProject }
            )

            SidebarLinkRow(
                title: "Active Reader",
                systemImage: "book.pages",
                isActive: isActiveReaderActive,
                action: { router.openActiveReader() }
            )

            SidebarLinkRow(
                title: "Voice Lab",
                systemImage: "mic",
                isActive: isVoiceLabActive,
                action: { router.selectedRoute = .voiceLab }
            )
        }
    }

    private var isLibraryActive: Bool {
        if case .library = router.selectedRoute { return true }
        return false
    }

    private var isNewProjectActive: Bool {
        if case .newProject = router.selectedRoute { return true }
        return false
    }

    private var isActiveReaderActive: Bool {
        if case .activeReader = router.selectedRoute { return true }
        return false
    }

    private var isVoiceLabActive: Bool {
        if case .voiceLab = router.selectedRoute { return true }
        return false
    }

    private var isSettingsActive: Bool {
        if case .settings = router.selectedRoute { return true }
        return false
    }
}

private struct SidebarLinkRow: View {
    let title: String
    let systemImage: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AurisSpacing.sm) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? AurisColors.accent : AurisColors.textSecondary)
                    .frame(width: 18)

                Text(title)
                    .font(AurisFonts.body)
                    .foregroundStyle(isActive ? AurisColors.accent : AurisColors.textPrimary)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, AurisSpacing.sm)
            .padding(.vertical, AurisSpacing.sm)
            .frame(maxWidth: .infinity)
            .background(
                ZStack(alignment: .leading) {
                    if isActive {
                        Color(red: 231.0 / 255.0, green: 229.0 / 255.0, blue: 228.0 / 255.0, opacity: 0.3)
                        Rectangle()
                            .fill(AurisColors.accent)
                            .frame(width: 4)
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
        }
        .buttonStyle(.plain)
    }
}
