import Foundation

struct AppSettings: Codable, Identifiable, Hashable {
    let defaultVoiceProfileID: UUID?
    let defaultBindingColor: String
    let modelIsDownloaded: Bool
    let modelVersion: String?

    var id: String {
        "app-settings"
    }
}
