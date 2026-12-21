nonisolated struct PRState: Hashable, Sendable {
    var hasChangesRequested: Bool
    var isApproved: Bool
    var approvals: Int
    /// More than one when the user holds the pull request back for a second approval.
    var approvalsWanted: Int
    var hasPassingChecks: Bool
    var hasFailingChecks: Bool
    var hasPendingChecks: Bool
    var hasConflicts: Bool
    var unresolvedThreadCount: Int
    /// Open review threads where a reviewer has the last word, and whose they are.
    var openCommentCount: Int
    var commenters: [String]
    /// Who approved and asked for something along with it, while the user hasn't reacted yet.
    var approvalNoteAuthor: String?
    var reviewers: [String]
    var isReviewed: Bool
    var isInMergeQueue: Bool
    /// A branch rule stops the merge, whatever the reviews and checks say.
    var isBlocked: Bool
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
        self.approvalsWanted = max(approvalsWanted, 1)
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

    var isBroken: Bool { hasFailingChecks || hasConflicts }

    /// Nothing is wrong with it; reviewers are only waiting for answers.
    var needsOnlyAnswers: Bool { openCommentCount > 0 && !hasChangesRequested && !isBroken }

    /// What's broken, shown to a reviewer as well as to the author.
    var faults: [String] {
        var result: [String] = []
        if hasFailingChecks { result.append("checks failing") }
        if hasConflicts { result.append("conflicts") }
        return result
    }

    var reasons: [String] {
        (hasChangesRequested ? ["changes requested"] : []) + faults + (openCommentsLabel.map { [$0] } ?? [])
    }

    var openCommentsLabel: String? {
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
