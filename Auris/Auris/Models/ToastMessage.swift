import Foundation
import SwiftUI

enum ToastStyle {
    case success
    case warning
    case error
    
    var color: Color {
        switch self {
        case .success: return Color.green
        case .warning: return Color.orange
        case .error: return AurisColors.destructive
        }
    }
    
    var icon: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }
}

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let style: ToastStyle
    let message: String
}
