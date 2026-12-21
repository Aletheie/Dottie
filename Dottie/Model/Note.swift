import Foundation

nonisolated struct Note: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var text: String
    var createdAt: Date
    var doneAt: Date?

    var isDone: Bool { doneAt != nil }
}
