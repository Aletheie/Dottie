import Foundation
@testable import Dottie

enum Fixtures {
    static let me = "anna-test"
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static func ago(days: Double = 0, hours: Double = 0) -> Date {
        now.addingTimeInterval(-(days * Age.day + hours * 3_600))
    }

    // MARK: - Pull requests

    static func pr(
        _ id: String,
        number: Int,
        author: String? = me,
        decision: ReviewState? = nil,
        checks: String? = nil,
        mergeable: String? = "MERGEABLE",
        draft: Bool = false,
        reviews: [ReviewState] = [],
        reviewers: [String] = [],
        teams: [String] = [],
        unresolved: Int = 0,
        head: String? = nil,
        base: String? = nil,
        stackedOn parent: Int? = nil,
        mergeState: String? = nil,
        created: Date = ago(days: 10),
        updated: Date = ago(hours: 2),
        requests: [(login: String?, at: Date)] = []
    ) -> PullRequestNode {
        let commit = CommitNode(commit: CommitRef(statusCheckRollup: checks.map { StatusRollup(state: $0) }))
        let requested = reviewers.map { ReviewRequestNode(requestedReviewer: UserRef(login: $0)) }
            + teams.map { ReviewRequestNode(requestedReviewer: UserRef(name: $0)) }
        // A resolved thread rides along, so a count of all threads would be one too many.
        let threads = (0..<unresolved).map { _ in ThreadNode(isResolved: false) } + [ThreadNode(isResolved: true)]
        let timeline = requests.map { request in
            TimelineNode(createdAt: request.at, requestedReviewer: UserRef(login: request.login))
        }
        return PullRequestNode(
            id: id,
            number: number,
            title: "Pull request \(id)",
            url: "https://github.com/acme/app/pull/\(number)",
            isDraft: draft,
            createdAt: created,
            updatedAt: updated,
            repository: RepositoryRef(nameWithOwner: "acme/app", defaultBranchRef: BranchRef(name: "main")),
            author: author.map { UserRef(login: $0) },
            reviewDecision: decision,
            mergeable: mergeable,
            commits: Connection([commit]),
            reviewRequests: Connection(requested),
            latestOpinionatedReviews: Connection(reviews.map { ReviewNode(state: $0) }),
            reviewThreads: Connection(threads),
            timelineItems: Connection(timeline),
            headRefName: head,
            baseRefName: base,
            baseRef: BaseRef(associatedPullRequests: Connection(parent.map { [PullRequestStub(number: $0)] } ?? [])),
            mergeStateStatus: mergeState
        )
    }

    // MARK: - Follow-ups

    static func said(_ login: String, at time: Date, bot: Bool = false, note: String? = nil) -> ActivityNode {
        ActivityNode(author: ActorRef(typename: bot ? "Bot" : "User", login: login), createdAt: time, note: note)
    }

    static func review(_ login: String, _ state: ReviewState, at time: Date, note: String? = nil) -> ActivityNode {
        ActivityNode(author: ActorRef(typename: "User", login: login), submittedAt: time, state: state, note: note)
    }

    static func thread(openedBy opener: String, lastBy latest: String, at time: Date, resolved: Bool = false) -> ThreadNode {
        ThreadNode(
            isResolved: resolved,
            opener: Connection([said(opener, at: time.addingTimeInterval(-3_600))]),
            latest: Connection([said(latest, at: time)])
        )
    }

    /// Someone else's pull request I took part in.
    static func followed(
        _ id: String,
        number: Int,
        author: String = "carol",
        draft: Bool = false,
        myReview: ReviewState? = nil,
        reviewedAt: Date = ago(days: 2),
        lastCommit: Date? = nil,
        broughtUpToDate: Date? = nil,
        comments: [ActivityNode] = [],
        threads: [ThreadNode] = [],
        assignees: [String] = []
    ) -> PullRequestNode {
        var node = pr(id, number: number, author: author, draft: draft)
        node.commits = Connection([CommitNode(commit: CommitRef(committedDate: lastCommit))] + (broughtUpToDate.map {
            [CommitNode(commit: CommitRef(committedDate: $0, parents: ParentCount(totalCount: 2)))]
        } ?? []))
        node.viewerLatestReview = myReview.map { ActivityNode(submittedAt: reviewedAt, state: $0) }
        node.comments = Connection(comments)
        node.recentThreads = Connection(threads)
        node.assignees = Connection(assignees.map { UserRef(login: $0) })
        return node
    }

    /// What was said on one of my own pull requests, as the follow-ups request reports it.
    /// - Parameters:
    ///   - broughtUpToDate: a merge commit on top of my last change.
    ///   - verdicts: each reviewer's latest approval or request for changes.
    ///   - reviews: each reviewer's latest review of any kind.
    ///   - repliedInReview: my last answer in a review thread.
    static func activity(
        _ id: String,
        lastCommit: Date = ago(days: 2),
        broughtUpToDate: Date? = nil,
        comments: [ActivityNode] = [],
        threads: [ThreadNode] = [],
        verdicts: [ActivityNode] = [],
        reviews: [ActivityNode] = [],
        repliedInReview: Date? = nil
    ) -> PullRequestNode {
        var commits = [CommitNode(commit: CommitRef(committedDate: lastCommit, parents: ParentCount(totalCount: 1)))]
        if let broughtUpToDate {
            commits.append(CommitNode(commit: CommitRef(committedDate: broughtUpToDate, parents: ParentCount(totalCount: 2))))
        }
        return PullRequestNode(
            id: id,
            commits: Connection(commits),
            viewerLatestReview: repliedInReview.map { ActivityNode(submittedAt: $0, state: .commented) },
            latestReviews: Connection(reviews),
            verdicts: Connection(verdicts),
            comments: Connection(comments),
            recentThreads: Connection(threads)
        )
    }

    static func release(
        _ id: String,
        number: Int,
        commitAuthors: [String],
        totalCommits: Int? = nil,
        myReview: ReviewState? = nil,
        author: String = "release-bot"
    ) -> PullRequestNode {
        var node = pr(
            id, number: number, author: author, head: "release/v2.8.0", base: "production", created: ago(hours: 3)
        )
        var commits = Connection(commitAuthors.map { login in
            CommitNode(commit: CommitRef(author: CommitAuthor(user: UserRef(login: login))))
        })
        commits.totalCount = totalCommits ?? commitAuthors.count
        node.commits = commits
        node.viewerLatestReview = myReview.map { ActivityNode(submittedAt: ago(hours: 1), state: $0) }
        return node
    }

    static func followUps(
        reviewed: [PullRequestNode] = [],
        involved: [PullRequestNode] = [],
        talked: [IssueNode] = [],
        mine: [PullRequestNode] = []
    ) -> FollowUpsData {
        FollowUpsData(
            reviewed: SearchResult(reviewed),
            involved: SearchResult(involved),
            talked: SearchResult(talked),
            mine: SearchResult(mine)
        )
    }

    static let approvedPassing = pr("M1", number: 1, decision: .approved, checks: "SUCCESS", updated: ago(hours: 1))
    static let approvedByReviewOnly = pr("M2", number: 2, decision: nil, reviews: [.approved], updated: ago(hours: 3))
    static let changesRequested = pr("M3", number: 3, decision: .changesRequested, checks: "SUCCESS")
    static let approvedConflicting = pr("M4", number: 4, decision: .approved, checks: "SUCCESS", mergeable: "CONFLICTING")
    static let waitingOnBob = pr("M5", number: 5, decision: .reviewRequired, reviewers: ["bob"], updated: ago(days: 5))
    static let draft = pr("M6", number: 6, draft: true)
    static let approvedPending = pr("M7", number: 7, decision: .approved, checks: "PENDING")

    static let mine = [
        approvedPassing, approvedByReviewOnly, changesRequested, approvedConflicting,
        waitingOnBob, draft, approvedPending,
    ]

    /// Review A was asked of me directly three days ago; B went to my team only.
    static let reviewA = pr(
        "A", number: 20, author: "carol", decision: .reviewRequired,
        created: ago(days: 9), requests: [(login: "dave", at: ago(days: 1)), (login: "Anna-Test", at: ago(days: 3))]
    )
    static let reviewB = pr(
        "B", number: 21, author: "dave", decision: .reviewRequired,
        created: ago(days: 8), requests: [(login: nil, at: ago(days: 4))]
    )

    // MARK: - Issues

    static func issue(
        _ id: String,
        number: Int,
        author: String? = me,
        assignees: [String] = [],
        labels: [String] = [],
        updated: Date = ago(days: 1),
        comments: [ActivityNode] = [],
        pulls: [PullRequestStub] = []
    ) -> IssueNode {
        IssueNode(
            id: id,
            number: number,
            title: "Issue \(id)",
            url: "https://github.com/acme/app/issues/\(number)",
            createdAt: ago(days: 30),
            updatedAt: updated,
            repository: RepositoryRef(nameWithOwner: "acme/app"),
            author: author.map { UserRef(login: $0) },
            assignees: Connection(assignees.map { UserRef(login: $0) }),
            labels: Connection(labels.map { LabelRef(name: $0) }),
            comments: Connection(comments),
            pulls: Connection(pulls)
        )
    }

    static let issueBoth = issue("I1", number: 40, assignees: [me], labels: ["bug", "p1", "backend"])
    static let issueAssignedOnly = issue("I2", number: 41, author: "bob", assignees: [me], updated: ago(days: 4))
    static let issueCreatedUnassigned = issue("I3", number: 42)
    static let issueCreatedForOthers = issue("I4", number: 43, assignees: ["bob", "carol"])

    // MARK: - Mentions

    static func comment(
        _ author: String?,
        _ body: String,
        at time: Date,
        reacted: Bool = false,
        url: String? = nil
    ) -> CommentNode {
        CommentNode(
            author: author.map { UserRef(login: $0) },
            body: body,
            createdAt: time,
            submittedAt: time,
            url: url,
            reactionGroups: LossyArray([ReactionGroup(viewerHasReacted: false), ReactionGroup(viewerHasReacted: reacted)])
        )
    }

    static func mention(
        _ id: String,
        number: Int,
        isPullRequest: Bool = false,
        author: String? = "erin",
        body: String = "Nothing to see in the description.",
        created: Date = ago(days: 20),
        comments: [CommentNode] = [],
        reviews: [CommentNode] = [],
        threads: [ThreadNode] = []
    ) -> MentionNode {
        MentionNode(
            typename: isPullRequest ? "PullRequest" : "Issue",
            id: id,
            number: number,
            title: "Thread \(id)",
            url: "https://github.com/acme/app/issues/\(number)",
            createdAt: created,
            updatedAt: ago(hours: 1),
            body: body,
            repository: RepositoryRef(nameWithOwner: "acme/app"),
            author: author.map { UserRef(login: $0) },
            reactionGroups: LossyArray([ReactionGroup(viewerHasReacted: false)]),
            comments: Connection(comments),
            reviews: isPullRequest ? Connection(reviews) : nil,
            reviewThreads: isPullRequest ? Connection(threads) : nil
        )
    }

    /// T1: bob asked a day ago, nothing from me.
    static let t1 = mention("T1", number: 50, comments: [
        comment("bob", "@anna-test can you look?", at: ago(days: 1), url: "https://github.com/acme/app/issues/50#issuecomment-1"),
    ])
    /// T2: bob pinged two days ago, I commented a day ago.
    static let t2 = mention("T2", number: 51, comments: [
        comment("bob", "ping @Anna-Test", at: ago(days: 2)),
        comment(me, "On it.", at: ago(days: 1)),
    ])
    /// T3: the mention sits in a review thread that is resolved.
    static let t3 = mention("T3", number: 52, isPullRequest: true, threads: [
        ThreadNode(isResolved: true, comments: Connection([comment("bob", "@anna-test is this right?", at: ago(hours: 6))])),
    ])
    /// T4: I reacted to the mention.
    static let t4 = mention("T4", number: 53, comments: [
        comment("bob", "@anna-test FYI", at: ago(hours: 8), reacted: true),
    ])
    /// T5: a longer handle and an email address, neither is a mention of me.
    static let t5 = mention("T5", number: 54, comments: [
        comment("bob", "cc @anna-test-other and x@anna-test.dev", at: ago(hours: 4)),
    ])
    /// T6: I commented five hours ago, then a review body mentioned me three hours ago.
    static let t6 = mention(
        "T6", number: 55, isPullRequest: true,
        comments: [comment(me, "Pushed a fix.", at: ago(hours: 5))],
        reviews: [comment("frank", "@anna-test please check the edge case", at: ago(hours: 3), url: "https://github.com/acme/app/pull/55#pullrequestreview-9")]
    )

    static let mentionNodes = [t1, t2, t3, t4, t5, t6]

    // MARK: - Responses

    static func boardData(
        direct: [PullRequestNode] = [reviewA],
        anyone: [PullRequestNode] = [reviewA, reviewB],
        mine: [PullRequestNode] = Fixtures.mine,
        assigned: [IssueNode] = [issueBoth, issueAssignedOnly],
        created: [IssueNode] = [issueBoth, issueCreatedUnassigned, issueCreatedForOthers]
    ) -> BoardData {
        BoardData(
            viewer: UserRef(login: me),
            direct: SearchResult(direct),
            anyone: SearchResult(anyone),
            mine: SearchResult(mine),
            assigned: SearchResult(assigned),
            created: SearchResult(created)
        )
    }

    static func mentionsData(_ nodes: [MentionNode] = mentionNodes) -> MentionsData {
        MentionsData(
            viewer: UserRef(login: me),
            prs: SearchResult(nodes.filter { $0.typename == "PullRequest" }),
            issues: SearchResult(nodes.filter { $0.typename != "PullRequest" })
        )
    }

    static func board(hideStamps: [String: Date] = [:], pins: [Pin] = []) -> Board {
        BoardBuilder.build(
            board: boardData(),
            mentions: MentionFinder.result(in: mentionsData(), me: me),
            now: now,
            hideStamps: hideStamps,
            pins: pins
        )
    }
}

extension BoardBuilder {
    /// Takes the mentions as GitHub returns them; the app runs them through `MentionFinder` once per refresh.
    static func build(
        board data: BoardData,
        mentions: MentionsData?,
        followUps: FollowUpsData? = nil,
        releases: [PullRequestNode] = [],
        priorityBranchPrefix: String = PriorityBranch.defaultPrefix,
        twoApprovalIDs: Set<String> = [],
        now: Date,
        hideStamps: [String: Date] = [:]
    ) -> Board {
        let me = data.viewer?.login ?? mentions?.viewer?.login ?? ""
        let found = mentions.map { MentionFinder.result(in: $0, me: me) } ?? MentionsResult()
        return build(
            board: data,
            mentions: found,
            followUps: followUps,
            releases: releases,
            priorityBranchPrefix: priorityBranchPrefix,
            twoApprovalIDs: twoApprovalIDs,
            now: now,
            hideStamps: hideStamps
        )
    }
}

extension Board {
    func ids(in kind: SectionKind) -> [String] {
        items(in: kind).map(\.id)
    }
}

extension BoardItem {
    var labelTexts: [String] { labels.map(\.text) }
}
