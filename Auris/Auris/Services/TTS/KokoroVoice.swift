import Foundation

/// A built-in Kokoro preset voice. The `id` is the voice file name without extension.
nonisolated struct KokoroVoice: Identifiable, Hashable {
    enum Accent: String, CaseIterable {
        case american = "American"
        case british = "British"
    }

    enum Gender: String {
        case female = "Female"
        case male = "Male"
    }

    let id: String
    let name: String
    let accent: Accent
    let gender: Gender

    var subtitle: String { "\(accent.rawValue) · \(gender.rawValue)" }

    static let defaultID = "af_heart"

    static let all: [KokoroVoice] = [
        KokoroVoice(id: "af_heart", name: "Heart", accent: .american, gender: .female),
        KokoroVoice(id: "af_bella", name: "Bella", accent: .american, gender: .female),
        KokoroVoice(id: "af_nicole", name: "Nicole", accent: .american, gender: .female),
        KokoroVoice(id: "af_sarah", name: "Sarah", accent: .american, gender: .female),
        KokoroVoice(id: "af_sky", name: "Sky", accent: .american, gender: .female),
        KokoroVoice(id: "af_nova", name: "Nova", accent: .american, gender: .female),
        KokoroVoice(id: "af_alloy", name: "Alloy", accent: .american, gender: .female),
        KokoroVoice(id: "af_aoede", name: "Aoede", accent: .american, gender: .female),
        KokoroVoice(id: "af_jessica", name: "Jessica", accent: .american, gender: .female),
        KokoroVoice(id: "af_kore", name: "Kore", accent: .american, gender: .female),
        KokoroVoice(id: "af_river", name: "River", accent: .american, gender: .female),
        KokoroVoice(id: "am_adam", name: "Adam", accent: .american, gender: .male),
        KokoroVoice(id: "am_echo", name: "Echo", accent: .american, gender: .male),
        KokoroVoice(id: "am_eric", name: "Eric", accent: .american, gender: .male),
        KokoroVoice(id: "am_fenrir", name: "Fenrir", accent: .american, gender: .male),
        KokoroVoice(id: "am_liam", name: "Liam", accent: .american, gender: .male),
        KokoroVoice(id: "am_michael", name: "Michael", accent: .american, gender: .male),
        KokoroVoice(id: "am_onyx", name: "Onyx", accent: .american, gender: .male),
        KokoroVoice(id: "am_puck", name: "Puck", accent: .american, gender: .male),
        KokoroVoice(id: "bf_alice", name: "Alice", accent: .british, gender: .female),
        KokoroVoice(id: "bf_emma", name: "Emma", accent: .british, gender: .female),
        KokoroVoice(id: "bf_isabella", name: "Isabella", accent: .british, gender: .female),
        KokoroVoice(id: "bf_lily", name: "Lily", accent: .british, gender: .female),
        KokoroVoice(id: "bm_daniel", name: "Daniel", accent: .british, gender: .male),
        KokoroVoice(id: "bm_fable", name: "Fable", accent: .british, gender: .male),
        KokoroVoice(id: "bm_george", name: "George", accent: .british, gender: .male),
        KokoroVoice(id: "bm_lewis", name: "Lewis", accent: .british, gender: .male),
    ]

    static func voice(withID id: String) -> KokoroVoice? {
        all.first { $0.id == id }
    }
}
