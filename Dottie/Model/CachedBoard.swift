import Foundation

/// Written to disk, so whole comments and the token must never become part of it.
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
