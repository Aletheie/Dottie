import Foundation

nonisolated enum Ranking {
    private static let pickLimit = 5
    private static let fallbackPickLimit = 3

    /// A higher score comes first. Waiting adds to it day by day, up to a cap: a review request
    /// passes a reviewer's open comments after a day, a pull request that's ready to merge after
    /// two and a half days, a mention after five, and a team request never passes any of them.
    private enum Score {
        static let merge: Double = 95
        /// Reviewers are in the middle of it and often an answer is all that's left before the merge.
        static let answer: Double = 85
        static let review: Double = 80
        static let changesRequested: Double = 80
        static let broken: Double = 72
        static let mention: Double = 65
        static let teamReview: Double = 35
        /// Enough to put anything on a release branch above everything else.
        static let releaseBoost: Double = 100

        static func aged(
            _ base: Double,
            for item: BoardItem,
            now: Date,
            perDay: Double = 6,
            cap: Double = 40
        ) -> Double {
            base + min(Age.days(from: item.since, to: now) * perDay, cap)
        }
    }

    static func picks(for board: Board, now: Date) -> [Pick] {
        func wait(_ item: BoardItem) -> String {
            Age.text(from: item.since, to: now)
        }

        var scored = board.countedItems(in: .ready).map {
            pick($0, score: Score.merge, verb: "Merge", reason: mergeReason($0))
        }
        scored += board.items(in: .reviewDirect).filter { !$0.isDraft }.map { item in
            pick(
                item,
                score: Score.aged(Score.review, for: item, now: now),
                verb: "Review",
                reason: item.carriesMyChanges
                    ? "Your changes are in it, open for \(wait(item))."
                    : "\(item.author) has been waiting \(wait(item))."
            )
        }
        scored += board.items(in: .needsAuthor).map { item in
            if let state = item.state, state.needsOnlyAnswers {
                return pick(item, score: Score.answer, verb: "Answer", reason: answerReason(state))
            }
            return pick(
                item,
                score: item.state?.hasChangesRequested == true ? Score.changesRequested : Score.broken,
                verb: "Fix",
                reason: sentence((item.state?.reasons ?? []).joined(separator: ", "))
            )
        }
        scored += board.items(in: .mentions).map { item in
            pick(
                item,
                score: Score.aged(Score.mention, for: item, now: now),
                verb: "Reply",
                reason: "\(item.author) mentioned you, \(wait(item)) without a reply."
            )
        }
        scored += board.items(in: .reviewTeam).filter { !$0.isDraft }.map { item in
            pick(
                item,
                score: Score.aged(Score.teamReview, for: item, now: now, perDay: 3, cap: 20),
                verb: "Take a look",
                reason: "Requested from your team, waiting \(wait(item))."
            )
        }

        if scored.isEmpty {
            // An issue with a pull request already open for it has been picked up.
            return board.items(in: .assigned).filter { !$0.isInProgress }.prefix(fallbackPickLimit).map { item in
                Pick(item: item, score: 0, verb: "Pick up", reason: "Assigned to you, last activity \(wait(item)) ago.")
            }
        }

        let ranked = scored.stablySorted { left, right in
            left.score != right.score ? left.score > right.score : left.item.since < right.item.since
        }
        return Array(ranked.prefix(pickLimit))
    }

    private static func pick(_ item: BoardItem, score: Double, verb: String, reason: String) -> Pick {
        switch item.target {
        case .intoRelease(let branch):
            Pick(item: item, score: score + Score.releaseBoost, verb: verb, reason: "Goes into \(branch). \(reason)")
        case .fromRelease:
            Pick(item: item, score: score + Score.releaseBoost, verb: verb, reason: "A release. \(reason)")
        default:
            Pick(item: item, score: score, verb: verb, reason: reason)
        }
    }

    private static func answerReason(_ state: PRState) -> String {
        let one = state.openCommentCount == 1
        let comments = "\(state.openCommentCount) \(one ? "comment" : "comments") "
            + "from \(Person.list(of: state.commenters))"
        if state.isApproved {
            return "Approved, with \(comments) to answer first."
        }
        return "\(comments) \(one ? "is" : "are") waiting for your answer."
    }

    private static func mergeReason(_ item: BoardItem) -> String {
        let approval = (item.state?.approvals ?? 0) > 1 ? "\(item.state?.approvals ?? 0) approvals" : "Approved"
        let start = item.state?.hasPassingChecks == true ? "\(approval) and checks passed." : "\(approval)."
        if let who = item.state?.approvalNoteAuthor {
            return "\(start) \(who) left a note with the approval."
        }
        if case .branch(let name) = item.target {
            return "\(start) Merges into \(name)."
        }
        if item.state?.isBehind == true {
            return "\(start) Update the branch, then merge."
        }
        switch item.state?.unresolvedThreadCount ?? 0 {
        case 0: return "\(start) Just hit merge."
        case 1: return "\(start) 1 thread is still open."
        case let open: return "\(start) \(open) threads are still open."
        }
    }

    private static func sentence(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst() + "."
    }
}
