import Foundation

/// The last board, kept on disk to show something right after launch. It holds what the rows show,
/// which for a mention is a short excerpt. Whole comments and the token are never part of it.
nonisolated struct CachedBoard: Codable, Sendable {
    var savedAt: Date
    var scope: OwnerScope
    var board: BoardData
    var mentions: MentionsResult
    var followUps: FollowUpsData?
    var releases: [PullRequestNode]
    var priorityBranch: String

    /// Releases found for another prefix would be the wrong branches.
    mutating func setPriorityBranch(_ prefix: String) {
        guard prefix != priorityBranch else { return }
        priorityBranch = prefix
        releases = []
    }
}
