nonisolated struct PRState: Hashable, Sendable {
    var changesRequested: Bool
    var approved: Bool
    var passed: Bool
    var failing: Bool
    var pending: Bool
    var conflicts: Bool
    var unresolved: Int
    var reviewers: [String]
    var reviewed: Bool
    var inMergeQueue: Bool
    /// A branch rule stops the merge, whatever the reviews and checks say.
    var blocked: Bool
    var behind: Bool

    init(_ pr: PullRequestNode) {
        let reviews = pr.latestOpinionatedReviews?.items ?? []
        let decision = pr.reviewDecision

        let checks = pr.commits?.items.first?.commit?.statusCheckRollup?.state
        // Repositories without branch protection report no overall decision,
        // so there the individual reviews decide.
        changesRequested = decision == .changesRequested
            || (decision == nil && reviews.contains { $0.state == .changesRequested })
        approved = decision == .approved
            || (decision == nil && !changesRequested && reviews.contains { $0.state == .approved })
        passed = checks == "SUCCESS"
        failing = checks == "FAILURE" || checks == "ERROR"
        pending = checks == "PENDING" || checks == "EXPECTED"
        conflicts = pr.mergeable == "CONFLICTING"
        unresolved = (pr.reviewThreads?.items ?? []).count { $0.isResolved == false }
        reviewers = (pr.reviewRequests?.items ?? []).compactMap { request in
            request.requestedReviewer?.login ?? request.requestedReviewer?.name
        }
        reviewed = !reviews.isEmpty
        inMergeQueue = pr.isInMergeQueue == true
        blocked = pr.mergeStateStatus == "BLOCKED"
        behind = pr.mergeStateStatus == "BEHIND"
    }

    var readyToMerge: Bool {
        approved && !pending && !needsAuthor && !inMergeQueue && !blocked
    }

    var needsAuthor: Bool { changesRequested || failing || conflicts }

    /// What's broken, shown to a reviewer as well as to the author.
    var faults: [String] {
        var result: [String] = []
        if failing { result.append("checks failing") }
        if conflicts { result.append("conflicts") }
        return result
    }

    var reasons: [String] {
        (changesRequested ? ["changes requested"] : []) + faults
    }

    var unresolvedLabel: String? {
        guard unresolved > 0 else { return nil }
        return unresolved == 1 ? "1 unresolved thread" : "\(unresolved) unresolved threads"
    }
}
