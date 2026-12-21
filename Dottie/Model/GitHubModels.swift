import Foundation

// Everything is optional on purpose: GitHub can leave out any field,
// return null nodes, or return empty objects for items the token cannot see.

/// Drops null elements and elements that fail to decode, instead of failing the whole response.
nonisolated struct LossyArray<Element: Codable & Sendable>: Codable, Sendable {
    var elements: [Element]

    init(_ elements: [Element]) {
        self.elements = elements
    }

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var result: [Element] = []
        while !container.isAtEnd {
            let index = container.currentIndex
            do {
                if let value = try container.decode(Element?.self) {
                    result.append(value)
                }
            } catch {
                _ = try? container.decode(SkippedValue.self)
            }
            if container.currentIndex == index { break }
        }
        elements = result
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        for element in elements {
            try container.encode(element)
        }
    }
}

/// Decodes successfully from any JSON value, so a bad element can be stepped over.
private nonisolated struct SkippedValue: Decodable {
    init(from decoder: Decoder) throws {}
}

nonisolated struct Connection<Node: Codable & Sendable>: Codable, Sendable {
    var nodes: LossyArray<Node>?
    var totalCount: Int?

    init(_ nodes: [Node] = []) {
        self.nodes = LossyArray(nodes)
    }

    var items: [Node] { nodes?.elements ?? [] }
}

nonisolated struct SearchResult<Node: Codable & Sendable>: Codable, Sendable {
    var issueCount: Int?
    var nodes: LossyArray<Node>?

    init(_ nodes: [Node] = []) {
        self.nodes = LossyArray(nodes)
        issueCount = nodes.count
    }

    var items: [Node] { nodes?.elements ?? [] }

    /// How many GitHub found, which can be more than it returned.
    var total: Int { issueCount ?? items.count }
}

/// A user, an organization or a team: a user has a login, a team only a name.
nonisolated struct UserRef: Codable, Sendable {
    var login: String?
    var name: String?
}

/// The state of a review or the overall decision. A struct, not an enum,
/// so a value GitHub adds later still decodes.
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

    enum CodingKeys: String, CodingKey {
        case typename = "__typename"
        case login
    }

    var isBot: Bool {
        typename == "Bot" || (login?.hasSuffix("[bot]") ?? false)
    }
}

/// A comment or a review reduced to who and when. Of a review's text only `note` is kept,
/// made while decoding: the whole body goes no further, so it never reaches the cache.
nonisolated struct ActivityNode: Codable, Sendable {
    var author: ActorRef?
    var createdAt: Date?
    var submittedAt: Date?
    var state: ReviewState?
    var note: String?

    var time: Date? { submittedAt ?? createdAt }

    private enum CodingKeys: String, CodingKey {
        case author, createdAt, submittedAt, state, note, body
    }

    init(
        author: ActorRef? = nil,
        createdAt: Date? = nil,
        submittedAt: Date? = nil,
        state: ReviewState? = nil,
        note: String? = nil
    ) {
        self.author = author
        self.createdAt = createdAt
        self.submittedAt = submittedAt
        self.state = state
        self.note = note
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        author = try container.decodeIfPresent(ActorRef.self, forKey: .author)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
        submittedAt = try container.decodeIfPresent(Date.self, forKey: .submittedAt)
        state = try container.decodeIfPresent(ReviewState.self, forKey: .state)
        // GitHub sends `body`, the cache holds the `note` made from it.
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
    /// OPEN, MERGED or CLOSED, where the query asks for it.
    var state: String?
    var isDraft: Bool?
}

/// The branch a pull request merges into, with the open pull requests that come out of it.
nonisolated struct BaseRef: Codable, Sendable {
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

    var isMerge: Bool { (parents?.totalCount ?? 1) > 1 }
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
    /// Aliases in the follow-ups query: the thread's first and last comment.
    var opener: Connection<ActivityNode>?
    var latest: Connection<ActivityNode>?
}

nonisolated struct TimelineNode: Codable, Sendable {
    var createdAt: Date?
    var requestedReviewer: UserRef?
}

/// What a pull request, an issue and a conversation share, with one fallback each
/// for the fields GitHub can leave out.
nonisolated protocol ListedNode {
    var number: Int? { get }
    var title: String? { get }
    var url: String? { get }
    var repository: RepositoryRef? { get }
    var author: UserRef? { get }
    var updatedAt: Date? { get }
}

nonisolated extension ListedNode {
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
    /// The rest comes with the follow-ups query; `recentThreads` is its alias for `reviewThreads`
    /// and `verdicts` the one for `latestOpinionatedReviews`, there with who, when and what they wrote.
    var assignees: Connection<UserRef>?
    var viewerLatestReview: ActivityNode?
    var latestReviews: Connection<ActivityNode>?
    var verdicts: Connection<ActivityNode>?
    var comments: Connection<ActivityNode>?
    var recentThreads: Connection<ThreadNode>?

    /// The newest commit that isn't a merge. Bringing a branch up to date changes nothing
    /// a reviewer has to look at and answers nobody.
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
    /// Alias for `closedByPullRequestsReferences`: the pull requests that will close the issue.
    var pulls: Connection<PullRequestStub>?
}

nonisolated struct ConversationNode: Codable, Sendable, ListedNode {
    var typename: String?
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

    enum CodingKeys: String, CodingKey {
        case typename = "__typename"
        case id, number, title, url, createdAt, updatedAt, body, repository, author
        case reactionGroups, comments, reviews, reviewThreads
    }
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
    /// The user's latest merged pull requests: where their changes may be waiting in a release.
    var merged: SearchResult<PullRequestNode>?
}

nonisolated struct ReleaseRepository: Codable, Sendable {
    var refs: Connection<ReleaseBranch>?
}

nonisolated struct ReleaseBranch: Codable, Sendable {
    var name: String?
    var associatedPullRequests: Connection<PullRequestNode>?
}

/// One entry per repository asked about, under the alias the query gave it;
/// nil for a repository GitHub couldn't resolve.
typealias ReleasesData = [String: ReleaseRepository?]

nonisolated struct MentionsData: Codable, Sendable {
    var viewer: UserRef?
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

nonisolated struct GraphQLErrorEntry: Codable, Sendable {
    var message: String?
    var type: String?
}

nonisolated struct GraphQLEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
    var data: Payload?
    var errors: LossyArray<GraphQLErrorEntry>?
    /// Present on some non-GraphQL error bodies, such as a bad token.
    var message: String?
}

nonisolated enum GitHubJSON {
    /// GitHub sends ISO 8601 timestamps; a few endpoints add fractional seconds.
    static func parseDate(_ string: String) -> Date? {
        if let date = try? Date(string, strategy: .iso8601) {
            return date
        }
        return try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parseDate(string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not an ISO 8601 date")
            }
            return date
        }
        return decoder
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
