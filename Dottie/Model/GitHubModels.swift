import Foundation

// Everything is optional on purpose: GitHub can leave out any field, or return an empty object
// for an item the token cannot see. A name its schema doesn't have is an alias from `GraphQLDocuments`.

/// Also a team, which has a name but no login.
nonisolated struct UserRef: Codable, Sendable {
    var login: String?
    var name: String?
}

/// A struct, not an enum, so a value GitHub adds later still decodes.
nonisolated struct ReviewState: RawRepresentable, Codable, Hashable, Sendable, ExpressibleByStringLiteral {
    var rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    init(stringLiteral value: String) {
        rawValue = value
    }

    static let approved: ReviewState = "APPROVED"
    static let changesRequested: ReviewState = "CHANGES_REQUESTED"
    static let commented: ReviewState = "COMMENTED"
    static let dismissed: ReviewState = "DISMISSED"
    static let reviewRequired: ReviewState = "REVIEW_REQUIRED"
}

nonisolated struct BranchRef: Codable, Sendable {
    var name: String?
}

nonisolated struct RepositoryRef: Codable, Sendable {
    var nameWithOwner: String?
    var defaultBranchRef: BranchRef?
}

nonisolated struct ActorRef: Codable, Sendable {
    var typename: String?
    var login: String?

    private enum CodingKeys: String, CodingKey {
        case typename = "__typename"
        case login
    }

    var isBot: Bool {
        typename == "Bot" || (login?.hasSuffix("[bot]") ?? false)
    }
}

/// GitHub sends a `body`; only the `note` made from it while decoding is kept,
/// so the whole text never reaches the cache.
nonisolated struct ActivityNode: Sendable {
    var author: ActorRef?
    var createdAt: Date?
    var submittedAt: Date?
    var state: ReviewState?
    var note: String?

    var time: Date? { submittedAt ?? createdAt }
}

nonisolated extension ActivityNode: Codable {
    private enum CodingKeys: String, CodingKey {
        case author, createdAt, submittedAt, state, note, body
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        author = try container.decodeIfPresent(ActorRef.self, forKey: .author)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
        submittedAt = try container.decodeIfPresent(Date.self, forKey: .submittedAt)
        state = try container.decodeIfPresent(ReviewState.self, forKey: .state)
        if let kept = try container.decodeIfPresent(String.self, forKey: .note) {
            note = kept
        } else if author?.isBot != true, let body = try container.decodeIfPresent(String.self, forKey: .body) {
            note = ReviewNote.excerpt(of: body, isApproval: state == .approved)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(author, forKey: .author)
        try container.encodeIfPresent(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(submittedAt, forKey: .submittedAt)
        try container.encodeIfPresent(state, forKey: .state)
        try container.encodeIfPresent(note, forKey: .note)
    }
}

nonisolated struct PullRequestStub: Codable, Sendable {
    var number: Int?
    var state: String?
    var isDraft: Bool?
}

nonisolated struct BaseRef: Codable, Sendable {
    /// GitHub lists here the pull requests that come out of the branch, not those that merge into it.
    var associatedPullRequests: Connection<PullRequestStub>?
}

nonisolated struct LabelRef: Codable, Sendable {
    var name: String?
}

nonisolated struct StatusRollup: Codable, Sendable {
    var state: String?
}

nonisolated struct CommitAuthor: Codable, Sendable {
    var user: UserRef?
}

nonisolated struct ParentCount: Codable, Sendable {
    var totalCount: Int?
}

nonisolated struct Commit: Codable, Sendable {
    var statusCheckRollup: StatusRollup?
    var committedDate: Date?
    var author: CommitAuthor?
    var parents: ParentCount?

    fileprivate var isMerge: Bool { (parents?.totalCount ?? 1) > 1 }
}

nonisolated struct CommitNode: Codable, Sendable {
    var commit: Commit?
}

nonisolated struct ReviewRequestNode: Codable, Sendable {
    var requestedReviewer: UserRef?
}

nonisolated struct ReviewNode: Codable, Sendable {
    var state: ReviewState?
}

nonisolated struct ReactionGroup: Codable, Sendable {
    var viewerHasReacted: Bool?
}

nonisolated struct CommentNode: Codable, Sendable {
    var author: UserRef?
    var body: String?
    var createdAt: Date?
    var submittedAt: Date?
    var url: String?
    var reactionGroups: LossyArray<ReactionGroup>?
}

nonisolated struct ThreadNode: Codable, Sendable {
    var isResolved: Bool?
    var comments: Connection<CommentNode>?
    var opener: Connection<ActivityNode>?
    var latest: Connection<ActivityNode>?
}

nonisolated struct TimelineNode: Codable, Sendable {
    var createdAt: Date?
    var requestedReviewer: UserRef?
}

nonisolated protocol ListedNode {
    var id: String? { get }
    var number: Int? { get }
    var title: String? { get }
    var url: String? { get }
    var repository: RepositoryRef? { get }
    var author: UserRef? { get }
    var updatedAt: Date? { get }
}

nonisolated extension ListedNode {
    var shownID: String { id ?? "" }
    var shownTitle: String { title ?? "Untitled" }
    var shownNumber: Int { number ?? 0 }
    var repoName: String { repository?.nameWithOwner ?? "" }
    var authorLogin: String { author?.login ?? Login.ghost }
    var link: URL? { url.flatMap(URL.init(string:)) }
}

nonisolated struct PullRequestNode: Codable, Sendable, ListedNode {
    var id: String?
    var number: Int?
    var title: String?
    var url: String?
    var isDraft: Bool?
    var createdAt: Date?
    var updatedAt: Date?
    var repository: RepositoryRef?
    var author: UserRef?
    var reviewDecision: ReviewState?
    var mergeable: String?
    var commits: Connection<CommitNode>?
    var reviewRequests: Connection<ReviewRequestNode>?
    var latestOpinionatedReviews: Connection<ReviewNode>?
    var reviewThreads: Connection<ThreadNode>?
    var timelineItems: Connection<TimelineNode>?
    var headRefName: String?
    var baseRefName: String?
    var baseRef: BaseRef?
    var mergeStateStatus: String?
    var isInMergeQueue: Bool?
    var assignees: Connection<UserRef>?
    var viewerLatestReview: ActivityNode?
    var latestReviews: Connection<ActivityNode>?
    var verdicts: Connection<ActivityNode>?
    var comments: Connection<ActivityNode>?
    var recentThreads: Connection<ThreadNode>?

    /// Merges don't count: bringing a branch up to date changes nothing a reviewer has to look at
    /// and answers nobody.
    var lastChange: Date? {
        (commits?.items ?? []).compactMap(\.commit).filter { !$0.isMerge }.compactMap(\.committedDate).max()
    }
}

nonisolated struct IssueNode: Codable, Sendable, ListedNode {
    var id: String?
    var number: Int?
    var title: String?
    var url: String?
    var createdAt: Date?
    var updatedAt: Date?
    var repository: RepositoryRef?
    var author: UserRef?
    var assignees: Connection<UserRef>?
    var labels: Connection<LabelRef>?
    var comments: Connection<ActivityNode>?
    var pulls: Connection<PullRequestStub>?
}

nonisolated struct ConversationNode: Codable, Sendable, ListedNode {
    var id: String?
    var number: Int?
    var title: String?
    var url: String?
    var createdAt: Date?
    var updatedAt: Date?
    var body: String?
    var repository: RepositoryRef?
    var author: UserRef?
    var reactionGroups: LossyArray<ReactionGroup>?
    var comments: Connection<CommentNode>?
    var reviews: Connection<CommentNode>?
    var reviewThreads: Connection<ThreadNode>?
}

nonisolated struct BoardData: Codable, Sendable {
    var viewer: UserRef?
    var direct: SearchResult<PullRequestNode>?
    var anyone: SearchResult<PullRequestNode>?
    var mine: SearchResult<PullRequestNode>?
    var assigned: SearchResult<IssueNode>?
    var created: SearchResult<IssueNode>?
}

nonisolated struct FollowUpsData: Codable, Sendable {
    var reviewed: SearchResult<PullRequestNode>?
    var involved: SearchResult<PullRequestNode>?
    var talked: SearchResult<IssueNode>?
    var mine: SearchResult<PullRequestNode>?
    var merged: SearchResult<PullRequestNode>?
}

nonisolated struct ReleaseRepository: Codable, Sendable {
    var refs: Connection<ReleaseBranch>?
}

nonisolated struct ReleaseBranch: Codable, Sendable {
    var name: String?
    var associatedPullRequests: Connection<PullRequestNode>?
}

/// nil for a repository GitHub couldn't resolve.
typealias ReleasesData = [String: ReleaseRepository?]

nonisolated struct MentionsData: Codable, Sendable {
    var prs: SearchResult<ConversationNode>?
    var issues: SearchResult<ConversationNode>?
}

nonisolated struct OwnersData: Codable, Sendable {
    struct Viewer: Codable, Sendable {
        var login: String?
        var organizations: Connection<UserRef>?
    }

    var viewer: Viewer?
}
