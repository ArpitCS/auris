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
    let defaultBindingColor: String
    let modelVersion: String?
    let readingFontSizePreference: ReadingFontSizePreference
    let openAtLoginEnabled: Bool
    let voiceID: String

    var id: String {
        "app-settings"
    }

    init(
        defaultBindingColor: String,
        modelVersion: String?,
        readingFontSizePreference: ReadingFontSizePreference,
        openAtLoginEnabled: Bool,
        voiceID: String = KokoroVoice.defaultID
    ) {
        self.defaultBindingColor = defaultBindingColor
        self.modelVersion = modelVersion
        self.readingFontSizePreference = readingFontSizePreference
        self.openAtLoginEnabled = openAtLoginEnabled
        self.voiceID = voiceID
    }

    private enum CodingKeys: String, CodingKey {
        case defaultBindingColor
        case modelVersion
        case readingFontSizePreference
        case openAtLoginEnabled
        case voiceID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        defaultBindingColor = try container.decode(String.self, forKey: .defaultBindingColor)
        modelVersion = try container.decodeIfPresent(String.self, forKey: .modelVersion)
        readingFontSizePreference = try container.decodeIfPresent(ReadingFontSizePreference.self, forKey: .readingFontSizePreference) ?? .medium
        openAtLoginEnabled = try container.decodeIfPresent(Bool.self, forKey: .openAtLoginEnabled) ?? false
        voiceID = try container.decodeIfPresent(String.self, forKey: .voiceID) ?? KokoroVoice.defaultID
    }
}
