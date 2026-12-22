import Foundation

/// GitHub doesn't say anywhere that something may be waiting on the user.
/// Dottie infers it from who did what last, so it can be wrong.
nonisolated enum FollowUpFinder {
    /// Past this age a follow-up is history, not something waiting.
    static let staleAfter = 30 * Age.day

    /// - Parameters:
    ///   - mine: the user's pull requests that are ready to merge or with reviewers, each with
    ///     what reviewers left on it. Those that need the user for a firmer reason stay out.
    ///   - covered: ids the board already shows for a firmer reason, such as a review request or a mention.
    static func followUps(
        in data: FollowUpsData,
        mine: [(pr: PullRequestNode, feedback: Feedback)],
        excluding covered: Set<String>,
        me: String,
        now: Date
    ) -> [BoardItem] {
        guard !me.isEmpty else { return [] }
        var seen = covered
        var found: [BoardItem] = []

        for (pr, feedback) in mine {
            guard let id = pr.id, seen.insert(id).inserted else { continue }
            if let followUp = followUp(onMine: pr, feedback: feedback) { found.append(followUp) }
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

    /// The user's own pull request: an approval that asks for something, or a person's
    /// comment, since the user's last change or reply.
    private static func followUp(onMine pr: PullRequestNode, feedback: Feedback) -> BoardItem? {
        guard let oldest = feedback.remarks.first, let newest = feedback.remarks.last else { return nil }
        let told = feedback.approvalNote ?? newest

        let reason: String
        if told.isApproval {
            reason = "\(told.author) approved with a note."
        } else if feedback.remarks.count == 1 {
            reason = "\(told.author) commented after your last change."
        } else {
            reason = "\(feedback.remarks.count) comments came after your last change."
        }
        var followUp = followUp(for: pr, since: oldest.date, reason: reason)
        followUp.quote = told.text
        return followUp
    }

    private static func followUp(onOthers pr: PullRequestNode, me: String) -> BoardItem? {
        let review = pr.viewerLatestReview

        if pr.isDraft != true, let reviewedAt = review?.submittedAt,
           let lastCommit = pr.lastChange, lastCommit > reviewedAt {
            if review?.state == .changesRequested {
                return followUp(for: pr, since: lastCommit, reason: "New commits since you requested changes.")
            }
            if review?.state == .dismissed {
                return followUp(for: pr, since: lastCommit, reason: "New commits since your review, which was dismissed.")
            }
        }
        // After an approval, what follows is rarely a question back.
        guard review?.state != .approved else { return nil }

        let replies = (pr.recentThreads?.items ?? [])
            .filter { thread in
                thread.isResolved == false && Login.isSame(thread.opener?.items.first?.author?.login, as: me)
            }
            .compactMap { $0.latest?.items.last }
            .filter { Person.isSomeoneElse($0.author, than: me) }
        if let since = replies.compactMap(\.time).min() {
            let reason = replies.count == 1
                ? "1 reply to a review comment of yours."
                : "\(replies.count) replies to your review comments."
            return followUp(for: pr, since: since, reason: reason)
        }

        guard let after = remarksAfterMine(pr.comments?.items ?? [], me: me) else { return nil }
        return followUp(for: pr, since: after.since, reason: after.reason)
    }

    private static func followUp(onIssue issue: IssueNode, me: String) -> BoardItem? {
        guard let after = remarksAfterMine(issue.comments?.items ?? [], me: me) else { return nil }
        return followUp(for: issue, since: after.since, reason: after.reason)
    }

    private static func remarksAfterMine(_ comments: [ActivityNode], me: String) -> (since: Date, reason: String)? {
        guard let mine = latest(by: me, in: comments) else { return nil }
        let after = comments
            .filter { Person.isSomeoneElse($0.author, than: me) && ($0.time ?? .distantPast) > mine }
            .sorted { ($0.time ?? .distantPast) < ($1.time ?? .distantPast) }
        guard let first = after.first, let since = first.time, let newest = after.last else { return nil }
        let reason = after.count == 1
            ? "\(name(newest.author)) commented after you."
            : "\(after.count) comments came after yours."
        return (since, reason)
    }

    // MARK: - Helpers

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

    private static func latest(by me: String, in activity: [ActivityNode]) -> Date? {
        activity.filter { Login.isSame($0.author?.login, as: me) }.compactMap(\.time).max()
    }

    private static func name(_ author: ActorRef?) -> String {
        author?.login ?? "Someone"
    }
}
