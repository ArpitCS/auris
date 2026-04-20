import SwiftUI

struct ToastView: View {
    let toast: ToastMessage
    let onDismiss: () -> Void
    
    @State private var isHovered = false
    
    var body: some View {
        HStack(spacing: AurisSpacing.sm) {
            Image(systemName: toast.style.icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(toast.style.color)
            
            Text(toast.message)
                .font(AurisFonts.body)
                .foregroundColor(AurisColors.textPrimary)
                .padding(.trailing, AurisSpacing.xs)
            
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(isHovered ? AurisColors.textPrimary : AurisColors.textSecondary)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(4)
            .background(isHovered ? AurisColors.backgroundSecondary.opacity(0.5) : Color.clear)
            .clipShape(Circle())
            .onHover { hovering in
                isHovered = hovering
            }
        }
        .padding(.leading, AurisSpacing.md)
        .padding(.trailing, AurisSpacing.sm)
        .padding(.vertical, 10)
        .background(
            Capsule()
                .fill(AurisColors.surface)
                .shadow(color: Color.black.opacity(0.12), radius: 12, x: 0, y: 6)
        )
        .overlay(
            Capsule()
                .stroke(toast.style.color.opacity(0.6), lineWidth: 1.5)
        )
    }
}
