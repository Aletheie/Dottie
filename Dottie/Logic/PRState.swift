nonisolated struct PRState: Hashable, Sendable {
    var hasChangesRequested: Bool
    var isApproved: Bool
    var approvals: Int
    /// More than one when the user holds the pull request back for a second approval.
    var approvalsWanted: Int
    var hasPassingChecks: Bool
    private var hasFailingChecks: Bool
    var hasPendingChecks: Bool
    private var hasConflicts: Bool
    var unresolvedThreadCount: Int
    var openCommentCount: Int
    var commenters: [String]
    var approvalNoteAuthor: String?
    var reviewers: [String]
    var isReviewed: Bool
    var isInMergeQueue: Bool
    private var isBlocked: Bool
    var isBehind: Bool

    init(_ pr: PullRequestNode, feedback: Feedback? = nil, approvalsWanted: Int = 1) {
        let reviews = pr.latestOpinionatedReviews?.items ?? []
        let decision = pr.reviewDecision
        let checks = pr.commits?.items.last?.commit?.statusCheckRollup?.state

        // Repositories without branch protection report no overall decision,
        // so there the individual reviews decide.
        hasChangesRequested = decision == .changesRequested
            || (decision == nil && reviews.contains { $0.state == .changesRequested })
        isApproved = decision == .approved
            || (decision == nil && !hasChangesRequested && reviews.contains { $0.state == .approved })
        approvals = reviews.count { $0.state == .approved }
        self.approvalsWanted = approvalsWanted
        hasPassingChecks = checks == "SUCCESS"
        hasFailingChecks = checks == "FAILURE" || checks == "ERROR"
        hasPendingChecks = checks == "PENDING" || checks == "EXPECTED"
        hasConflicts = pr.mergeable == "CONFLICTING"
        unresolvedThreadCount = (pr.reviewThreads?.items ?? []).count { $0.isResolved == false }
        openCommentCount = feedback?.openCommentCount ?? 0
        commenters = feedback?.commenters ?? []
        approvalNoteAuthor = feedback?.approvalNote?.author
        reviewers = (pr.reviewRequests?.items ?? []).compactMap { request in
            request.requestedReviewer?.login ?? request.requestedReviewer?.name
        }
        isReviewed = !reviews.isEmpty
        isInMergeQueue = pr.isInMergeQueue == true
        isBlocked = pr.mergeStateStatus == "BLOCKED"
        isBehind = pr.mergeStateStatus == "BEHIND"
    }

    var hasEnoughApprovals: Bool {
        approvalsWanted <= 1 || approvals >= approvalsWanted
    }

    var isReadyToMerge: Bool {
        isApproved && hasEnoughApprovals && !hasPendingChecks && !needsAuthor && !isInMergeQueue && !isBlocked
    }

    var needsAuthor: Bool { hasChangesRequested || isBroken || openCommentCount > 0 }

    private var isBroken: Bool { hasFailingChecks || hasConflicts }

    var needsOnlyAnswers: Bool { openCommentCount > 0 && !hasChangesRequested && !isBroken }

    var faults: [String] {
        var result: [String] = []
        if hasFailingChecks { result.append("checks failing") }
        if hasConflicts { result.append("conflicts") }
        return result
    }

    var reasons: [String] {
        (hasChangesRequested ? ["changes requested"] : []) + faults + (openCommentsLabel.map { [$0] } ?? [])
    }

    private var openCommentsLabel: String? {
        guard openCommentCount > 0 else { return nil }
        return openCommentCount == 1 ? "1 comment to answer" : "\(openCommentCount) comments to answer"
    }

    /// Left out when the open comments are already named: they are the same threads.
    var unresolvedLabel: String? {
        guard unresolvedThreadCount > 0, openCommentCount == 0 else { return nil }
        return unresolvedThreadCount == 1 ? "1 unresolved thread" : "\(unresolvedThreadCount) unresolved threads"
    }

    var approvalLabel: String {
        approvals > 1 ? "\(approvals) approvals" : "approved"
    }
}
