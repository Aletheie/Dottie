#if DEBUG
import Foundation

enum PreviewData {
    static let me = "sam"
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static func model(
        warnings: [String] = [],
        selection: SectionKind = .start,
        selectsFirstItem: Bool = false,
        showsNotes: Bool = false,
        pinsLeftover: Bool = false
    ) -> AppModel {
        let model = AppModel.sample(
            board: board,
            mentions: mentions,
            followUps: followUps,
            releases: releases,
            twoApprovals: ["PR406"],
            pins: pinsLeftover ? [leftoverPin] : [],
            tasks: tasks,
            now: now,
            warnings: warnings,
            selection: selection
        )
        model.showsNotes = showsNotes
        if selectsFirstItem {
            model.selectedItemID = model.visibleItems.first?.id
        }
        return model
    }

    private static let leftoverPin = Pin(BoardItem(
        id: "PR388",
        kind: .reviewDirect,
        title: "fix(cart): keep the coupon after a reload",
        url: URL(string: "https://github.com/acme/storefront/pull/388"),
        repo: "acme/storefront",
        number: 388,
        author: "noor",
        since: ago(days: 6)
    ))

    private static let tasks = [
        NoteTask(text: "#412 (filters): resolve the conflict once #409 is in main", createdAt: ago(hours: 5)),
        NoteTask(text: "Ask lena for a second review of acme/checkout#77", createdAt: ago(hours: 5)),
        NoteTask(text: "Write up the search follow-up promised on #398", createdAt: ago(hours: 2)),
        NoteTask(text: "Update the issue text of #401", createdAt: ago(days: 1), doneAt: ago(hours: 3)),
    ]

    static func emptyModel() -> AppModel {
        AppModel.sample(board: BoardData(viewer: UserRef(login: me)), now: now)
    }

    static func failedModel() -> AppModel {
        AppModel.sample(board: nil, now: now, error: .notSignedIn)
    }

    private static func ago(days: Double = 0, hours: Double = 0) -> Date {
        now.addingTimeInterval(-(days * Age.day + hours * 3_600))
    }

    private static func pr(
        _ number: Int,
        _ title: String,
        repo: String = "acme/storefront",
        author: String = me,
        decision: ReviewState? = .reviewRequired,
        approvals: Int? = nil,
        checks: String? = "SUCCESS",
        mergeable: String = "MERGEABLE",
        draft: Bool = false,
        reviewers: [String] = [],
        unresolved: Int = 0,
        base: String = "main",
        stackedOn parent: Int? = nil,
        updated: Date,
        askedMe: Date? = nil
    ) -> PullRequestNode {
        PullRequestNode(
            id: "PR\(number)",
            number: number,
            title: title,
            url: "https://github.com/\(repo)/pull/\(number)",
            isDraft: draft,
            createdAt: updated.addingTimeInterval(-Age.day),
            updatedAt: updated,
            repository: RepositoryRef(nameWithOwner: repo, defaultBranchRef: BranchRef(name: "main")),
            author: UserRef(login: author),
            reviewDecision: decision,
            mergeable: mergeable,
            commits: Connection([CommitNode(commit: CommitRef(statusCheckRollup: checks.map { StatusRollup(state: $0) }))]),
            reviewRequests: Connection(reviewers.map {
                ReviewRequestNode(requestedReviewer: UserRef(login: $0))
            }),
            latestOpinionatedReviews: Connection(
                (0..<(approvals ?? (decision == .approved ? 1 : 0))).map { _ in ReviewNode(state: .approved) }
            ),
            reviewThreads: Connection((0..<unresolved).map { _ in ThreadNode(isResolved: false) }),
            timelineItems: Connection(askedMe.map {
                [TimelineNode(createdAt: $0, requestedReviewer: UserRef(login: me))]
            } ?? []),
            baseRefName: base,
            baseRef: BaseRef(associatedPullRequests: Connection(parent.map { [PullRequestStub(number: $0)] } ?? []))
        )
    }

    private static func issue(
        _ number: Int,
        _ title: String,
        repo: String = "acme/storefront",
        author: String = me,
        labels: [String] = [],
        pull: Int? = nil,
        updated: Date
    ) -> IssueNode {
        IssueNode(
            id: "I\(number)",
            number: number,
            title: title,
            url: "https://github.com/\(repo)/issues/\(number)",
            createdAt: updated.addingTimeInterval(-5 * Age.day),
            updatedAt: updated,
            repository: RepositoryRef(nameWithOwner: repo),
            author: UserRef(login: author),
            assignees: Connection([UserRef(login: me)]),
            labels: Connection(labels.map { LabelRef(name: $0) }),
            pulls: Connection(pull.map { [PullRequestStub(number: $0, state: "OPEN")] } ?? [])
        )
    }

    static let board = BoardData(
        viewer: UserRef(login: me),
        direct: SearchResult([
            pr(412, "Cache search results per locale", author: "noor", updated: ago(hours: 5), askedMe: ago(days: 3)),
            pr(87, "Retry failed webhook deliveries", repo: "acme/hooks", author: "ivo", checks: "FAILURE",
               updated: ago(hours: 2), askedMe: ago(hours: 6)),
            pr(433, "fix(checkout): round refunds the same way as charges", author: "lena", base: "release/2.8",
               updated: ago(hours: 1), askedMe: ago(hours: 4)),
        ]),
        anyone: SearchResult([
            pr(430, "Bump the linter and fix what it finds", author: "lena", updated: ago(hours: 20), askedMe: nil),
        ]),
        mine: SearchResult([
            pr(398, "Show prices with the visitor's currency", decision: .approved, approvals: 2, updated: ago(hours: 1)),
            pr(399, "Show taxes next to the converted price", decision: .approved, base: "feat/currency",
               stackedOn: 398, updated: ago(hours: 1)),
            pr(401, "feat(orders): paginate the order history", decision: .changesRequested, unresolved: 2, updated: ago(hours: 9)),
            pr(377, "chore: move checkout to the new payments client", decision: .approved, mergeable: "CONFLICTING",
               updated: ago(days: 2)),
            pr(403, "Remember the last used filters", decision: .approved, unresolved: 1, updated: ago(hours: 3)),
            pr(405, "Add a health check to the worker", repo: "acme/hooks", reviewers: ["noor"],
               updated: ago(days: 4)),
            pr(406, "Log slow queries in the worker", repo: "acme/hooks", decision: .approved, reviewers: ["ivo"],
               updated: ago(hours: 6)),
            pr(409, "Try streaming for the export endpoint", draft: true, updated: ago(days: 1)),
        ]),
        assigned: SearchResult([
            issue(350, "Search misses products with accents in their name", author: "lena", labels: ["bug"],
                  updated: ago(days: 2)),
            issue(362, "Show prices in the visitor's currency", author: "noor", pull: 398, updated: ago(days: 3)),
            issue(288, "Write down how refunds are rounded", updated: ago(days: 12)),
        ]),
        created: SearchResult([
            issue(350, "Search misses products with accents in their name", author: "lena", updated: ago(days: 2)),
            issue(301, "Checkout button jumps on slow connections", updated: ago(days: 6)),
        ])
    )

    static let followUps: FollowUpsData = {
        var reviewed = pr(415, "Send receipts from the new mail service", author: "ivo", updated: ago(hours: 7))
        reviewed.viewerLatestReview = ActivityNode(submittedAt: ago(days: 2), state: .changesRequested)
        reviewed.commits = Connection([CommitNode(commit: CommitRef(committedDate: ago(hours: 7)))])

        var assigned = pr(390, "Upgrade the payments SDK", author: "noor", decision: .approved, updated: ago(days: 1))
        assigned.assignees = Connection([UserRef(login: me)])

        let talked = IssueNode(
            id: "I277",
            number: 277,
            title: "Decide how long carts are kept",
            url: "https://github.com/acme/storefront/issues/277",
            createdAt: ago(days: 20),
            updatedAt: ago(hours: 26),
            repository: RepositoryRef(nameWithOwner: "acme/storefront"),
            author: UserRef(login: "lena"),
            comments: Connection([
                ActivityNode(author: ActorRef(typename: "User", login: me), createdAt: ago(days: 3)),
                ActivityNode(author: ActorRef(typename: "User", login: "lena"), createdAt: ago(hours: 26)),
            ])
        )
        // What reviewers left on my own pull requests: an approval that asks for something,
        // and a review comment nobody has answered.
        let noted = PullRequestNode(
            id: "PR398",
            commits: Connection([CommitNode(commit: CommitRef(committedDate: ago(days: 1)))]),
            verdicts: Connection([
                ActivityNode(
                    author: ActorRef(typename: "User", login: "lena"),
                    submittedAt: ago(hours: 2),
                    state: .approved,
                    note: "Looks good. One thing before you merge: can the rates come from the cache?"
                ),
            ])
        )
        let commented = PullRequestNode(
            id: "PR403",
            commits: Connection([CommitNode(commit: CommitRef(committedDate: ago(days: 1)))]),
            recentThreads: Connection([
                ThreadNode(
                    isResolved: false,
                    latest: Connection([
                        ActivityNode(author: ActorRef(typename: "User", login: "noor"), createdAt: ago(hours: 3)),
                    ])
                ),
            ])
        )
        return FollowUpsData(
            reviewed: SearchResult([reviewed]),
            involved: SearchResult([assigned]),
            talked: SearchResult([talked]),
            mine: SearchResult([noted, commented])
        )
    }()

    /// An open release that carries a commit of mine, which makes it a review nobody asked for by name.
    static let releases: [PullRequestNode] = {
        var release = pr(440, "Release 2.8.1", author: "release-bot", base: "production", updated: ago(hours: 1))
        release.headRefName = "release/2.8.1"
        release.createdAt = ago(hours: 2)
        release.commits = Connection([
            CommitNode(commit: CommitRef(author: CommitAuthor(user: UserRef(login: me)))),
        ])
        return [release]
    }()

    static let mentions = MentionsData(
        viewer: UserRef(login: me),
        prs: SearchResult([
            MentionNode(
                typename: "PullRequest",
                id: "PR420",
                number: 420,
                title: "Drop the legacy cart endpoint",
                url: "https://github.com/acme/storefront/pull/420",
                createdAt: ago(days: 3),
                updatedAt: ago(hours: 30),
                body: "Removes the old endpoint.",
                repository: RepositoryRef(nameWithOwner: "acme/storefront"),
                author: UserRef(login: "ivo"),
                comments: Connection([
                    NoteNode(
                        author: UserRef(login: "ivo"),
                        body: "@sam do you remember whether the mobile app still calls this? I'd rather not find out in production.",
                        createdAt: ago(hours: 30),
                        url: "https://github.com/acme/storefront/pull/420#issuecomment-1"
                    ),
                ])
            ),
        ]),
        issues: SearchResult()
    )
}
#endif
