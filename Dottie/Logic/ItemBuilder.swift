import Foundation

nonisolated struct ItemBuilder {
    private static let lateAfter = 2 * Age.day
    private static let nudgeAfter = 3 * Age.day

    let me: String
    let now: Date
    let priorityBranchPrefix: String

    func target(of pr: PullRequestNode) -> MergeTarget {
        MergeTarget(pr, priorityBranchPrefix: priorityBranchPrefix)
    }

    func reviewItem(_ pr: PullRequestNode, kind: SectionKind, carriesMyChanges: Bool = false) -> BoardItem {
        let state = PRState(pr)
        let since = requestDate(of: pr)
        let isDraft = pr.isDraft == true

        var labels: [ItemLabel] = []
        if carriesMyChanges { labels.append(ItemLabel(text: "your changes are in it")) }
        if isDraft { labels.append(ItemLabel(text: "draft")) }
        labels += state.faults.map { ItemLabel(text: $0, isAlert: true) }

        var item = item(for: pr, kind: kind, since: since, labels: labels, state: state)
        item.carriesMyChanges = carriesMyChanges
        item.isLate = kind.marksLate && !isDraft && now.timeIntervalSince(since) >= Self.lateAfter
        return item
    }

    private func requestDate(of pr: PullRequestNode) -> Date {
        let events = (pr.timelineItems?.items ?? []).filter { $0.createdAt != nil }
        let mine = events.filter { Login.isSame($0.requestedReviewer?.login, as: me) }
        return mine.compactMap(\.createdAt).max()
            ?? events.compactMap(\.createdAt).max()
            ?? pr.createdAt
            ?? .distantPast
    }

    func readyItem(_ pr: PullRequestNode, state: PRState) -> BoardItem {
        var labels = [ItemLabel(text: state.approvalLabel)]
        if state.hasPassingChecks { labels.append(ItemLabel(text: "checks passed")) }
        if state.isBehind { labels.append(ItemLabel(text: "branch out of date")) }
        if let author = state.approvalNoteAuthor { labels.append(ItemLabel(text: "note from \(author)")) }
        appendUnresolved(state, to: &labels)
        return item(for: pr, kind: .ready, since: lastActivity(pr), labels: labels, state: state)
    }

    func needsAuthorItem(_ pr: PullRequestNode, state: PRState, feedback: Feedback?) -> BoardItem {
        var labels = state.reasons.map { ItemLabel(text: $0, isAlert: true) }
        if state.isApproved { labels.append(ItemLabel(text: state.approvalLabel)) }
        appendUnresolved(state, to: &labels)
        // With nothing else wrong, the wait is the reviewer's, counted from the oldest open comment.
        let since = (state.needsOnlyAnswers ? feedback?.commentsSince : nil) ?? lastActivity(pr)
        var item = item(for: pr, kind: .needsAuthor, since: since, labels: labels, state: state)
        if let remark = feedback?.remarks.last(where: { $0.text != nil }), let text = remark.text {
            item.quote = "\(remark.author): \(text)"
        }
        return item
    }

    func withReviewersItem(_ pr: PullRequestNode, state: PRState) -> BoardItem {
        let since = lastActivity(pr)
        var labels = progressLabels(state) + reviewerLabels(state)
        if now.timeIntervalSince(since) >= Self.nudgeAfter {
            labels.append(ItemLabel(text: "idle, worth a nudge"))
        }
        appendUnresolved(state, to: &labels)
        return item(for: pr, kind: .withReviewers, since: since, labels: labels, state: state)
    }

    private func progressLabels(_ state: PRState) -> [ItemLabel] {
        if state.isInMergeQueue { return [ItemLabel(text: "in the merge queue")] }

        let checks = state.hasPendingChecks ? [ItemLabel(text: "checks running")] : []
        if !state.hasEnoughApprovals {
            return [ItemLabel(text: "\(state.approvals) of \(state.approvalsWanted) approvals")] + checks
        }
        guard state.isApproved else { return checks }
        let text = state.hasPendingChecks ? "approved, checks running" : "approved, blocked by a branch rule"
        return [ItemLabel(text: text)]
    }

    private func reviewerLabels(_ state: PRState) -> [ItemLabel] {
        if !state.reviewers.isEmpty {
            let names = state.reviewers.prefix(3).joined(separator: ", ")
            let more = state.reviewers.count > 3 ? " and others" : ""
            return [ItemLabel(text: "waiting on \(names)\(more)")]
        }
        if !state.isApproved && !state.isReviewed { return [ItemLabel(text: "no reviewer")] }
        return state.hasEnoughApprovals ? [] : [ItemLabel(text: "nobody else is asked")]
    }

    func draftItem(_ pr: PullRequestNode, state: PRState) -> BoardItem {
        let labels = state.faults.map { ItemLabel(text: $0, isAlert: true) }
        return item(for: pr, kind: .drafts, since: lastActivity(pr), labels: labels, state: state)
    }

    func assignedItem(_ issue: IssueNode) -> BoardItem {
        let names = (issue.labels?.items ?? []).compactMap(\.name).prefix(2)
        return item(for: issue, kind: .assigned, labels: names.map { ItemLabel(text: $0) })
    }

    private func closingPullRequestLabel(_ issue: IssueNode) -> (label: ItemLabel, isOpen: Bool)? {
        let pulls = (issue.pulls?.items ?? []).filter { $0.number != nil }
        if let open = pulls.first(where: { $0.state == "OPEN" }), let number = open.number {
            return (ItemLabel(text: open.isDraft == true ? "draft PR #\(number)" : "in PR #\(number)"), true)
        }
        // After the merge, the issue stays open until the change reaches the default branch.
        if let merged = pulls.last(where: { $0.state == "MERGED" }), let number = merged.number {
            return (ItemLabel(text: "PR #\(number) merged"), false)
        }
        return nil
    }

    func assignedPullRequestItem(_ pr: PullRequestNode) -> BoardItem {
        var labels = [ItemLabel(text: "pull request")]
        if pr.isDraft == true { labels.append(ItemLabel(text: "draft")) }
        if PRState(pr).isApproved { labels.append(ItemLabel(text: "approved")) }
        return item(for: pr, kind: .assigned, since: lastActivity(pr), labels: labels, state: nil)
    }

    func unsureReleaseItem(_ pr: PullRequestNode) -> BoardItem {
        FollowUpFinder.followUp(
            for: pr,
            since: pr.createdAt ?? pr.updatedAt ?? .distantPast,
            reason: "An open release, too long to tell whether your changes are in it."
        )
    }

    func createdItem(_ issue: IssueNode) -> BoardItem {
        let assignees = (issue.assignees?.items ?? []).compactMap(\.login)
        let text = assignees.isEmpty ? "unassigned" : "assigned to " + assignees.joined(separator: ", ")
        return item(for: issue, kind: .created, labels: [ItemLabel(text: text)])
    }

    func mentionItem(_ hit: MentionHit) -> BoardItem {
        BoardItem(
            id: hit.nodeID + HiddenItems.mentionSuffix,
            kind: .mentions,
            title: hit.title,
            url: hit.url.flatMap(URL.init(string:)),
            repo: hit.repo,
            number: hit.number,
            author: hit.who,
            since: hit.since,
            updatedAt: hit.updatedAt,
            labels: hit.count > 1 ? [ItemLabel(text: "\(hit.count) mentions")] : [],
            isLate: now.timeIntervalSince(hit.since) >= Self.lateAfter,
            quote: hit.quote
        )
    }

    private func item(
        for pr: PullRequestNode,
        kind: SectionKind,
        since: Date,
        labels: [ItemLabel],
        state: PRState?
    ) -> BoardItem {
        let target = target(of: pr)
        // Where it merges comes first: it changes how to read everything after it.
        var labels = labels
        if let targetLabel = target.label(readyToMerge: kind == .ready) {
            labels.insert(ItemLabel(text: targetLabel), at: 0)
        }
        return BoardItem(
            id: pr.shownID,
            kind: kind,
            title: pr.shownTitle,
            url: pr.link,
            repo: pr.repoName,
            number: pr.shownNumber,
            author: pr.authorLogin,
            since: since,
            updatedAt: pr.updatedAt,
            labels: labels,
            isDraft: pr.isDraft == true,
            target: target,
            state: state
        )
    }

    private func item(for issue: IssueNode, kind: SectionKind, labels: [ItemLabel]) -> BoardItem {
        let pr = closingPullRequestLabel(issue)
        return BoardItem(
            id: issue.shownID,
            kind: kind,
            title: issue.shownTitle,
            url: issue.link,
            repo: issue.repoName,
            number: issue.shownNumber,
            author: issue.authorLogin,
            since: issue.updatedAt ?? issue.createdAt ?? .distantPast,
            updatedAt: issue.updatedAt,
            labels: (pr.map { [$0.label] } ?? []) + labels,
            isInProgress: pr?.isOpen == true
        )
    }

    private func lastActivity(_ pr: PullRequestNode) -> Date {
        pr.updatedAt ?? pr.createdAt ?? .distantPast
    }

    private func appendUnresolved(_ state: PRState, to labels: inout [ItemLabel]) {
        if let text = state.unresolvedLabel {
            labels.append(ItemLabel(text: text))
        }
    }
}
