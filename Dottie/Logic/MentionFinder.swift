import Foundation

nonisolated enum MentionFinder {
    private struct Event {
        var author: String?
        var body: String
        var time: Date
        var url: String?
        var viewerHasReacted: Bool
        var isResolved: Bool
    }

    static func result(in data: MentionsData, me: String) -> MentionsResult {
        let prs = data.prs?.items ?? []
        let issues = data.issues?.items ?? []
        return MentionsResult(
            hits: hits(in: prs + issues, me: me),
            truncation: Truncation(
                shown: prs.count + issues.count,
                total: (data.prs?.total ?? 0) + (data.issues?.total ?? 0)
            )
        )
    }

    static func hits(in nodes: [ConversationNode], me: String) -> [MentionHit] {
        nodes.uniqued(by: \.id).compactMap { hit(in: $0, me: me) }
    }

    private static func hit(in node: ConversationNode, me: String) -> MentionHit? {
        let events = events(of: node)
        let myLatest = events.filter { Login.isSame($0.author, as: me) }.map(\.time).max()

        let unanswered = events
            .filter { event in
                guard !Login.isSame(event.author, as: me), !event.viewerHasReacted, !event.isResolved else {
                    return false
                }
                if let myLatest, event.time <= myLatest { return false }
                return containsMention(of: me, in: event.body)
            }
            .sorted { $0.time < $1.time }

        guard let oldest = unanswered.first, let newest = unanswered.last else { return nil }
        return MentionHit(
            nodeID: node.shownID,
            title: node.shownTitle,
            repo: node.repoName,
            number: node.shownNumber,
            updatedAt: node.updatedAt,
            since: oldest.time,
            url: newest.url ?? node.url,
            who: newest.author ?? Login.ghost,
            quote: Markdown.excerpt(of: newest.body),
            count: unanswered.count
        )
    }

    private static func events(of node: ConversationNode) -> [Event] {
        let opening = node.createdAt.map { createdAt in
            Event(
                author: node.author?.login,
                body: node.body ?? "",
                time: createdAt,
                url: node.url,
                viewerHasReacted: hasReacted(node.reactionGroups),
                isResolved: false
            )
        }
        let comments = (node.comments?.items ?? []).compactMap { event($0, at: $0.createdAt) }
        // A review that was never submitted is still a private draft.
        let reviews = (node.reviews?.items ?? []).compactMap { event($0, at: $0.submittedAt) }
        let threadComments = (node.reviewThreads?.items ?? []).flatMap { thread in
            (thread.comments?.items ?? []).compactMap {
                event($0, at: $0.createdAt, isResolved: thread.isResolved == true)
            }
        }
        return [opening].compactMap(\.self) + comments + reviews + threadComments
    }

    private static func event(_ comment: CommentNode, at time: Date?, isResolved: Bool = false) -> Event? {
        guard let time else { return nil }
        return Event(
            author: comment.author?.login,
            body: comment.body ?? "",
            time: time,
            url: comment.url,
            viewerHasReacted: hasReacted(comment.reactionGroups),
            isResolved: isResolved
        )
    }

    private static func hasReacted(_ groups: LossyArray<ReactionGroup>?) -> Bool {
        groups?.elements.contains { $0.viewerHasReacted == true } ?? false
    }

    /// `@login` counts only as a whole handle: `@login-other` and `x@login.dev` are someone else.
    static func containsMention(of login: String, in body: String) -> Bool {
        guard !login.isEmpty else { return false }
        let handle = "@" + login
        var searchStart = body.startIndex

        while let range = body.range(of: handle, options: .caseInsensitive, range: searchStart..<body.endIndex) {
            let before = range.lowerBound > body.startIndex ? body[body.index(before: range.lowerBound)] : nil
            let after = range.upperBound < body.endIndex ? body[range.upperBound] : nil

            let startsClean = before.map {
                !($0.isLetter || $0.isNumber || $0 == "_" || $0 == "/" || $0 == "-")
            } ?? true
            let endsClean = after.map { !($0.isLetter || $0.isNumber || $0 == "-") } ?? true
            if startsClean && endsClean { return true }

            searchStart = body.index(after: range.lowerBound)
        }
        return false
    }
}
