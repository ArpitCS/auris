import SwiftUI

/// Small building blocks that give every settings pane the same grouped-card look as the rest of the app.

struct SettingsSection<Content: View>: View {
    var title: String?
    var footer: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AurisSpacing.sm) {
            if let title {
                Text(title.uppercased())
                    .font(AurisFonts.small)
                    .tracking(1.6)
                    .foregroundStyle(AurisColors.textSecondary)
                    .padding(.leading, 2)
            }

            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AurisColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).stroke(AurisColors.border) }

            if let footer {
                Text(footer)
                    .font(AurisFonts.small)
                    .foregroundStyle(AurisColors.textSecondary)
                    .padding(.leading, 2)
            }
        }
    }
}

struct SettingsRow<Control: View>: View {
    let title: String
    var subtitle: String?
    var monospacedSubtitle = false
    @ViewBuilder var control: Control

    init(
        _ title: String, subtitle: String? = nil, monospacedSubtitle: Bool = false,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.subtitle = subtitle
        self.monospacedSubtitle = monospacedSubtitle
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: AurisSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(AurisFonts.body)
                    .foregroundStyle(AurisColors.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(monospacedSubtitle ? .system(size: 11, design: .monospaced) : AurisFonts.small)
                        .foregroundStyle(AurisColors.textSecondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: AurisSpacing.md)
            control
        }
        .padding(.horizontal, AurisSpacing.lg)
        .padding(.vertical, AurisSpacing.md - 2)
    }
}

struct SettingsDivider: View {
    var body: some View {
        Rectangle().fill(AurisColors.border).frame(height: 1).padding(.leading, AurisSpacing.lg)
    }
}

struct SettingsPill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(AurisFonts.small)
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }
}

struct SettingsButton: View {
    let title: String
    var icon: String?
    var prominent = false
    var destructive = false
    let action: () -> Void

    init(_ title: String, icon: String? = nil, prominent: Bool = false, destructive: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.prominent = prominent
        self.destructive = destructive
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(AurisFonts.small)
            .foregroundStyle(prominent ? Color.white : (destructive ? AurisColors.destructive : AurisColors.textPrimary))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(prominent ? AurisColors.accent : AurisColors.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: AurisRadius.button))
            .overlay {
                if !prominent {
                    RoundedRectangle(cornerRadius: AurisRadius.button).stroke(AurisColors.borderStrong)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
