import Foundation

nonisolated struct MentionHit: Codable, Hashable, Sendable {
    var nodeID: String
    var title: String
    var repo: String
    var number: Int
    var updatedAt: Date?
    var since: Date
    var url: String?
    var who: String
    var quote: String
    var count: Int
}

/// Kept between refreshes and in the cache. Of a comment it keeps a short excerpt, never the whole body.
nonisolated struct MentionsResult: Codable, Hashable, Sendable {
    var hits: [MentionHit] = []
    var truncation: Truncation?
}
