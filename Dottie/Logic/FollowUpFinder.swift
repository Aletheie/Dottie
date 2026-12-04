import Foundation

/// Something that may be waiting on the user. GitHub doesn't say so anywhere;
/// Dottie infers it from who did what last, so it can be wrong.
nonisolated struct FollowUp: Hashable, Sendable {
    var nodeID: String
    var title: String
    var url: URL?
    var repo: String
    var number: Int
    var author: String
    var updatedAt: Date?
    /// When the thing that may need an answer happened.
    var since: Date
    var reason: String
}

nonisolated enum FollowUpFinder {
    /// Past this age a follow-up is history, not something waiting.
    static let staleAfter = 30 * Age.day

    /// - Parameters:
    ///   - ownWaiting: the user's pull requests the board lists as waiting on someone else.
    ///   - covered: ids the board already shows for a firmer reason, such as a review request or a mention.
    static func find(
        in data: FollowUpsData,
        ownWaiting: [PullRequestNode],
        covered: Set<String>,
        me: String,
        now: Date
    ) -> [FollowUp] {
        guard !me.isEmpty else { return [] }
        var seen = covered
        var found: [FollowUp] = []

        var activityByID: [String: PullRequestNode] = [:]
        for pr in data.mine?.items ?? [] {
            if let id = pr.id { activityByID[id] = pr }
        }
        for pr in ownWaiting {
            guard let id = pr.id, let activity = activityByID[id], seen.insert(id).inserted else { continue }
            if let followUp = own(pr, activity: activity, id: id, me: me) { found.append(followUp) }
        }
        for pr in (data.reviewed?.items ?? []) + (data.involved?.items ?? []) {
            guard let id = pr.id, !id.isEmpty, seen.insert(id).inserted else { continue }
            if let followUp = other(pr, id: id, me: me) { found.append(followUp) }
        }
        for issue in data.talked?.items ?? [] {
            guard let id = issue.id, !id.isEmpty, seen.insert(id).inserted else { continue }
            if let followUp = conversation(issue, id: id, me: me) { found.append(followUp) }
        }

        return found.filter { now.timeIntervalSince($0.since) < staleAfter }
    }

    /// The user's own pull request: did a person say something after the user's last commit or comment?
    private static func own(_ pr: PullRequestNode, activity: PullRequestNode, id: String, me: String) -> FollowUp? {
        let comments = activity.comments?.items ?? []
        let lastCommit = activity.commits?.items.first?.commit?.committedDate
        let myLast = max(lastCommit ?? .distantPast, latest(by: me, in: comments) ?? .distantPast)

        let threads = (activity.recentThreads?.items ?? [])
            .filter { $0.isResolved == false }
            .compactMap { $0.latest?.items.last }
            .filter { isSomeoneElse($0.author, me) && ($0.time ?? .distantPast) > myLast }
        let remarks = (comments + (activity.latestReviews?.items ?? []).filter { $0.state == .commented })
            .filter { isSomeoneElse($0.author, me) && ($0.time ?? .distantPast) > myLast }

        let reason: String
        if threads.count == 1 {
            reason = "1 review comment came after your last change."
        } else if threads.count > 1 {
            reason = "\(threads.count) review comments came after your last change."
        } else if let newest = remarks.max(by: { ($0.time ?? .distantPast) < ($1.time ?? .distantPast) }) {
            reason = "\(name(newest.author)) commented after your last change."
        } else {
            return nil
        }
        guard let since = (threads + remarks).compactMap(\.time).min() else { return nil }
        return followUp(for: pr, id: id, since: since, reason: reason)
    }

    private static func other(_ pr: PullRequestNode, id: String, me: String) -> FollowUp? {
        let review = pr.viewerLatestReview
        let lastCommit = pr.commits?.items.first?.commit?.committedDate

        if pr.isDraft != true, let reviewedAt = review?.submittedAt, let lastCommit, lastCommit > reviewedAt {
            if review?.state == .changesRequested {
                return followUp(for: pr, id: id, since: lastCommit, reason: "New commits since you requested changes.")
            }
            if review?.state == .dismissed {
                return followUp(for: pr, id: id, since: lastCommit, reason: "New commits since your review, which was dismissed.")
            }
        }
        // After an approval, what follows is rarely a question back.
        guard review?.state != .approved else { return nil }

        let replies = (pr.recentThreads?.items ?? [])
            .filter { thread in
                thread.isResolved == false && Login.isSame(thread.opener?.items.first?.author?.login, as: me)
            }
            .compactMap { $0.latest?.items.last }
            .filter { isSomeoneElse($0.author, me) }
        if let since = replies.compactMap(\.time).min() {
            let reason = replies.count == 1
                ? "1 reply to a review comment of yours."
                : "\(replies.count) replies to your review comments."
            return followUp(for: pr, id: id, since: since, reason: reason)
        }

        guard let after = remarksAfterMine(pr.comments?.items ?? [], me: me) else { return nil }
        return followUp(for: pr, id: id, since: after.since, reason: after.reason)
    }

    private static func conversation(_ issue: IssueNode, id: String, me: String) -> FollowUp? {
        guard let after = remarksAfterMine(issue.comments?.items ?? [], me: me) else { return nil }
        return followUp(for: issue, id: id, since: after.since, reason: after.reason)
    }

    private static func remarksAfterMine(_ comments: [ActivityNode], me: String) -> (since: Date, reason: String)? {
        guard let mine = latest(by: me, in: comments) else { return nil }
        let after = comments
            .filter { isSomeoneElse($0.author, me) && ($0.time ?? .distantPast) > mine }
            .sorted { ($0.time ?? .distantPast) < ($1.time ?? .distantPast) }
        guard let first = after.first, let since = first.time, let newest = after.last else { return nil }
        let reason = after.count == 1
            ? "\(name(newest.author)) commented after you."
            : "\(after.count) comments came after yours."
        return (since, reason)
    }

    // MARK: - Helpers

    static func followUp(for node: some ListedNode, id: String, since: Date, reason: String) -> FollowUp {
        FollowUp(
            nodeID: id,
            title: node.shownTitle,
            url: node.link,
            repo: node.repoName,
            number: node.shownNumber,
            author: node.authorLogin,
            updatedAt: node.updatedAt,
            since: since,
            reason: reason
        )
    }

    private static func latest(by me: String, in activity: [ActivityNode]) -> Date? {
        activity.filter { Login.isSame($0.author?.login, as: me) }.compactMap(\.time).max()
    }

    /// Bots talk a lot and rarely wait for an answer.
    private static func isSomeoneElse(_ author: ActorRef?, _ me: String) -> Bool {
        guard let author, let login = author.login else { return false }
        return !author.isBot && !Login.isSame(login, as: me)
    }

    private static func name(_ author: ActorRef?) -> String {
        author?.login ?? "Someone"
    }
}
