nonisolated struct PRState: Hashable, Sendable {
    var changesRequested: Bool
    var approved: Bool
    var approvals: Int
    /// More than one when the user holds the pull request back for a second approval.
    var approvalsWanted: Int
    var passed: Bool
    var failing: Bool
    var pending: Bool
    var conflicts: Bool
    var unresolved: Int
    /// Open review threads where a reviewer has the last word, and whose they are.
    var openComments: Int
    var commenters: [String]
    /// Who approved and asked for something along with it, while the user hasn't reacted yet.
    var approvalNoteAuthor: String?
    var reviewers: [String]
    var reviewed: Bool
    var inMergeQueue: Bool
    /// A branch rule stops the merge, whatever the reviews and checks say.
    var blocked: Bool
    var behind: Bool

    init(_ pr: PullRequestNode, feedback: Feedback? = nil, approvalsWanted: Int = 1) {
        let reviews = pr.latestOpinionatedReviews?.items ?? []
        let decision = pr.reviewDecision

        let checks = pr.commits?.items.last?.commit?.statusCheckRollup?.state
        // Repositories without branch protection report no overall decision,
        // so there the individual reviews decide.
        changesRequested = decision == .changesRequested
            || (decision == nil && reviews.contains { $0.state == .changesRequested })
        approved = decision == .approved
            || (decision == nil && !changesRequested && reviews.contains { $0.state == .approved })
        approvals = reviews.count { $0.state == .approved }
        self.approvalsWanted = max(approvalsWanted, 1)
        passed = checks == "SUCCESS"
        failing = checks == "FAILURE" || checks == "ERROR"
        pending = checks == "PENDING" || checks == "EXPECTED"
        conflicts = pr.mergeable == "CONFLICTING"
        unresolved = (pr.reviewThreads?.items ?? []).count { $0.isResolved == false }
        openComments = feedback?.openComments ?? 0
        commenters = feedback?.commenters ?? []
        approvalNoteAuthor = feedback?.approvalNote?.who
        reviewers = (pr.reviewRequests?.items ?? []).compactMap { request in
            request.requestedReviewer?.login ?? request.requestedReviewer?.name
        }
        reviewed = !reviews.isEmpty
        inMergeQueue = pr.isInMergeQueue == true
        blocked = pr.mergeStateStatus == "BLOCKED"
        behind = pr.mergeStateStatus == "BEHIND"
    }

    var enoughApprovals: Bool {
        approvalsWanted <= 1 || approvals >= approvalsWanted
    }

    var readyToMerge: Bool {
        approved && enoughApprovals && !pending && !needsAuthor && !inMergeQueue && !blocked
    }

    var needsAuthor: Bool { changesRequested || isBroken || openComments > 0 }

    var isBroken: Bool { failing || conflicts }

    /// Nothing is wrong with it; reviewers are only waiting for answers.
    var needsOnlyAnswers: Bool { openComments > 0 && !changesRequested && !isBroken }

    /// What's broken, shown to a reviewer as well as to the author.
    var faults: [String] {
        var result: [String] = []
        if failing { result.append("checks failing") }
        if conflicts { result.append("conflicts") }
        return result
    }

    var reasons: [String] {
        (changesRequested ? ["changes requested"] : []) + faults + (openCommentsLabel.map { [$0] } ?? [])
    }

    var openCommentsLabel: String? {
        guard openComments > 0 else { return nil }
        return openComments == 1 ? "1 comment to answer" : "\(openComments) comments to answer"
    }

    /// Left out when the open comments are already named: they are the same threads.
    var unresolvedLabel: String? {
        guard unresolved > 0, openComments == 0 else { return nil }
        return unresolved == 1 ? "1 unresolved thread" : "\(unresolved) unresolved threads"
    }

    var approvalLabel: String {
        approvals > 1 ? "\(approvals) approvals" : "approved"
    }
}
