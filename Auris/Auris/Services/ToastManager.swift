import Foundation
import SwiftUI
import Combine

@MainActor
final class ToastManager: ObservableObject {
    static let shared = ToastManager()
    
    @Published var currentToast: ToastMessage?
    
    private var dismissTask: Task<Void, Never>?
    
    private init() {}
    
    func showToast(message: String, style: ToastStyle, duration: TimeInterval = 4.0) {
        dismissTask?.cancel()
        
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            currentToast = ToastMessage(style: style, message: message)
        }
        
        if duration > 0 {
            dismissTask = Task {
                try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
                guard !Task.isCancelled else { return }
                
                dismiss()
            }
        }
    }
    
    func dismiss() {
        dismissTask?.cancel()
        withAnimation(.easeIn(duration: 0.2)) {
            currentToast = nil
        }
    }
}
