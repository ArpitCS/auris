import Foundation
import Combine
import SwiftUI

struct AppAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    
    // Optional completion handler to know when dismissed
    var onDismiss: (() -> Void)? = nil
}

@MainActor
final class AlertManager: ObservableObject {
    static let shared = AlertManager()
    
    @Published var activeAlert: AppAlert?
    
    private init() {}
    
    func showAlert(title: String, message: String, onDismiss: (() -> Void)? = nil) {
        activeAlert = AppAlert(title: title, message: message, onDismiss: onDismiss)
    }
}
