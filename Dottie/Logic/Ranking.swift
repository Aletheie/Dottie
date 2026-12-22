import Foundation

nonisolated enum Ranking {
    private static let pickLimit = 5
    private static let suggestionLimit = 3

    /// The gaps are days of waiting: a review request passes an answer after one day and a merge
    /// after two and a half, a mention passes both after five, a team request never passes any of them.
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
        let scored = merges(on: board) + reviews(on: board, now: now) + fixes(on: board)
            + replies(on: board, now: now) + teamReviews(on: board, now: now)
        if scored.isEmpty { return suggestions(from: board, now: now) }

        let ranked = scored.stablySorted { left, right in
            left.score != right.score ? left.score > right.score : left.item.since < right.item.since
        }
        return Array(ranked.prefix(pickLimit))
    }

    private static func merges(on board: Board) -> [Pick] {
        board.countedItems(in: .ready).map {
            pick($0, score: Score.merge, verb: "Merge", reason: mergeReason($0))
        }
    }

    private static func reviews(on board: Board, now: Date) -> [Pick] {
        board.items(in: .reviewDirect).filter { !$0.isDraft }.map { item in
            pick(
                item,
                score: Score.aged(Score.review, for: item, now: now),
                verb: "Review",
                reason: item.carriesMyChanges
                    ? "Your changes are in it, open for \(wait(of: item, now: now))."
                    : "\(item.author) has been waiting \(wait(of: item, now: now))."
            )
        }
    }

    private static func fixes(on board: Board) -> [Pick] {
        board.items(in: .needsAuthor).map { item in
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
    }

    private static func replies(on board: Board, now: Date) -> [Pick] {
        board.items(in: .mentions).map { item in
            pick(
                item,
                score: Score.aged(Score.mention, for: item, now: now),
                verb: "Reply",
                reason: "\(item.author) mentioned you, \(wait(of: item, now: now)) without a reply."
            )
        }
    }

    private static func teamReviews(on board: Board, now: Date) -> [Pick] {
        board.items(in: .reviewTeam).filter { !$0.isDraft }.map { item in
            pick(
                item,
                score: Score.aged(Score.teamReview, for: item, now: now, perDay: 3, cap: 20),
                verb: "Take a look",
                reason: "Requested from your team, waiting \(wait(of: item, now: now))."
            )
        }
    }

    private static func suggestions(from board: Board, now: Date) -> [Pick] {
        board.items(in: .assigned).filter { !$0.isInProgress }.prefix(suggestionLimit).map { item in
            Pick(
                item: item,
                score: 0,
                verb: "Pick up",
                reason: "Assigned to you, last activity \(wait(of: item, now: now)) ago."
            )
        }
    }

    private static func wait(of item: BoardItem, now: Date) -> String {
        Age.text(from: item.since, to: now)
    }

    private static func pick(_ item: BoardItem, score: Double, verb: String, reason: String) -> Pick {
        switch item.target {
        case .intoRelease(let branch):
            Pick(item: item, score: score + Score.releaseBoost, verb: verb, reason: "Goes into \(branch). \(reason)")
        case .fromRelease:
            Pick(item: item, score: score + Score.releaseBoost, verb: verb, reason: "A release. \(reason)")
        case .standard, .stacked, .branch:
            Pick(item: item, score: score, verb: verb, reason: reason)
        }
    }

    private static func answerReason(_ state: PRState) -> String {
        let isSingle = state.openCommentCount == 1
        let commenters = Person.list(of: state.commenters)
        let comments = "\(state.openCommentCount) \(isSingle ? "comment" : "comments") from \(commenters)"
        if state.isApproved {
            return "Approved, with \(comments) to answer first."
        }
        return "\(comments) \(isSingle ? "is" : "are") waiting for your answer."
    }

    private static func mergeReason(_ item: BoardItem) -> String {
        let approvals = item.state?.approvals ?? 0
        let approval = approvals > 1 ? "\(approvals) approvals" : "Approved"
        let start = item.state?.hasPassingChecks == true ? "\(approval) and checks passed." : "\(approval)."
        if let author = item.state?.approvalNoteAuthor {
            return "\(start) \(author) left a note with the approval."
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
