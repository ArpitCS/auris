import Foundation

enum ReadingFontSizePreference: String, Codable, CaseIterable, Hashable {
    case small
    case medium
    case large

    var label: String {
        switch self {
        case .small:
            return "Small"
        case .medium:
            return "Medium"
        case .large:
            return "Large"
        }
    }
}

struct AppSettings: Codable, Identifiable, Hashable {
    let defaultVoiceProfileID: UUID?
    let defaultBindingColor: String
    let modelIsDownloaded: Bool
    let modelVersion: String?
    let readingFontSizePreference: ReadingFontSizePreference
    let openAtLoginEnabled: Bool

    var id: String {
        "app-settings"
    }

    init(
        defaultVoiceProfileID: UUID?,
        defaultBindingColor: String,
        modelIsDownloaded: Bool,
        modelVersion: String?,
        readingFontSizePreference: ReadingFontSizePreference,
        openAtLoginEnabled: Bool
    ) {
        self.defaultVoiceProfileID = defaultVoiceProfileID
        self.defaultBindingColor = defaultBindingColor
        self.modelIsDownloaded = modelIsDownloaded
        self.modelVersion = modelVersion
        self.readingFontSizePreference = readingFontSizePreference
        self.openAtLoginEnabled = openAtLoginEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case defaultVoiceProfileID
        case defaultBindingColor
        case modelIsDownloaded
        case modelVersion
        case readingFontSizePreference
        case openAtLoginEnabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        defaultVoiceProfileID = try container.decodeIfPresent(UUID.self, forKey: .defaultVoiceProfileID)
        defaultBindingColor = try container.decode(String.self, forKey: .defaultBindingColor)
        modelIsDownloaded = try container.decode(Bool.self, forKey: .modelIsDownloaded)
        modelVersion = try container.decodeIfPresent(String.self, forKey: .modelVersion)
        readingFontSizePreference = try container.decodeIfPresent(ReadingFontSizePreference.self, forKey: .readingFontSizePreference) ?? .medium
        openAtLoginEnabled = try container.decodeIfPresent(Bool.self, forKey: .openAtLoginEnabled) ?? false
    }
}
