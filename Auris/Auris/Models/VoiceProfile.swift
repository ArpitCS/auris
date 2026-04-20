import Foundation

struct VoiceProfile: Codable, Identifiable, Hashable {
    let id: UUID
    let name: String
    let referenceAudioURL: URL
    let createdAt: Date
    let durationSeconds: Double
}
