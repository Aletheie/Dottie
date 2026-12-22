import Foundation

/// GitHub doesn't say that something may be waiting on the user, so this is a guess from who did what last.
nonisolated enum FollowUpFinder {
    struct PullRequestWithFeedback {
        var pr: PullRequestNode
        var feedback: Feedback
    }

    private struct Trigger {
        var since: Date
        var reason: String
    }

    private static let staleAfter = 30 * Age.day

    static func followUps(
        in data: FollowUpsData,
        mine: [PullRequestWithFeedback],
        excluding covered: Set<String>,
        me: String,
        now: Date
    ) -> [BoardItem] {
        guard !me.isEmpty else { return [] }
        var seen = covered
        var found: [BoardItem] = []

        for own in mine {
            guard let id = own.pr.id, seen.insert(id).inserted else { continue }
            if let followUp = followUp(onMine: own.pr, feedback: own.feedback) { found.append(followUp) }
        }
        for pr in (data.reviewed?.items ?? []) + (data.involved?.items ?? []) {
            guard let id = pr.id, seen.insert(id).inserted else { continue }
            if let followUp = followUp(onOthers: pr, me: me) { found.append(followUp) }
        }
        for issue in data.talked?.items ?? [] {
            guard let id = issue.id, seen.insert(id).inserted else { continue }
            if let followUp = followUp(onIssue: issue, me: me) { found.append(followUp) }
        }

        return found.filter { now.timeIntervalSince($0.since) < staleAfter }
    }

    static func followUp(for node: some ListedNode, since: Date, reason: String) -> BoardItem {
        BoardItem(
            id: node.shownID + HiddenItems.maybeSuffix,
            kind: .maybe,
            title: node.shownTitle,
            url: node.link,
            repo: node.repoName,
            number: node.shownNumber,
            author: node.authorLogin,
            since: since,
            updatedAt: node.updatedAt,
            reason: reason
        )
    }

    private static func followUp(onMine pr: PullRequestNode, feedback: Feedback) -> BoardItem? {
        guard let oldest = feedback.remarks.first, let newest = feedback.remarks.last else { return nil }
        let remark = feedback.approvalNote ?? newest

        let reason = if remark.isApproval {
            "\(remark.author) approved with a note."
        } else if feedback.remarks.count == 1 {
            "\(remark.author) commented after your last change."
        } else {
            "\(feedback.remarks.count) comments came after your last change."
        }
        var followUp = followUp(for: pr, since: oldest.date, reason: reason)
        followUp.quote = remark.text
        return followUp
    }

    private static func followUp(onOthers pr: PullRequestNode, me: String) -> BoardItem? {
        // After an approval, what follows is rarely a question back.
        guard pr.viewerLatestReview?.state != .approved else { return nil }
        let trigger = newCommits(on: pr) ?? replies(on: pr, to: me) ?? comments(pr.comments, after: me)
        return trigger.map { followUp(for: pr, since: $0.since, reason: $0.reason) }
    }

    private static func followUp(onIssue issue: IssueNode, me: String) -> BoardItem? {
        comments(issue.comments, after: me).map { followUp(for: issue, since: $0.since, reason: $0.reason) }
    }

    private static func newCommits(on pr: PullRequestNode) -> Trigger? {
        guard pr.isDraft != true, let review = pr.viewerLatestReview, let reviewedAt = review.submittedAt,
              let lastCommit = pr.lastChange, lastCommit > reviewedAt else { return nil }
        if review.state == .changesRequested {
            return Trigger(since: lastCommit, reason: "New commits since you requested changes.")
        }
        if review.state == .dismissed {
            return Trigger(since: lastCommit, reason: "New commits since your review, which was dismissed.")
        }
        return nil
    }

    private static func replies(on pr: PullRequestNode, to me: String) -> Trigger? {
        let replies = (pr.recentThreads?.items ?? [])
            .filter { thread in
                thread.isResolved == false && Login.isSame(thread.opener?.items.first?.author?.login, as: me)
            }
            .compactMap { $0.latest?.items.last }
            .filter { Person.isSomeoneElse($0.author, than: me) }
        guard let since = replies.compactMap(\.time).min() else { return nil }
        let reason = replies.count == 1
            ? "1 reply to a review comment of yours."
            : "\(replies.count) replies to your review comments."
        return Trigger(since: since, reason: reason)
    }

    private static func comments(_ comments: Connection<ActivityNode>?, after me: String) -> Trigger? {
        let comments = comments?.items ?? []
        let mine = comments.filter { Login.isSame($0.author?.login, as: me) }
        guard let myLatest = mine.compactMap(\.time).max() else { return nil }
        let later = comments
            .filter { Person.isSomeoneElse($0.author, than: me) && ($0.time ?? .distantPast) > myLatest }
            .sorted { ($0.time ?? .distantPast) < ($1.time ?? .distantPast) }
        guard let since = later.first?.time, let author = later.last?.author?.login else { return nil }
        let reason = later.count == 1
            ? "\(author) commented after you."
            : "\(later.count) comments came after yours."
        return Trigger(since: since, reason: reason)
    }
}
