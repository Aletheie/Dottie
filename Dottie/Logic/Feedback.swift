import Foundation

nonisolated struct Feedback: Hashable, Sendable {
    struct Remark: Hashable, Sendable {
        var author: String
        var date: Date
        var text: String?
        var isApproval: Bool
    }

    /// A push doesn't settle an open thread; only an answer or resolving it does.
    var openCommentCount: Int
    var commenters: [String]
    var commentsSince: Date?
    var remarks: [Remark]

    var approvalNote: Remark? {
        remarks.last(where: \.isApproval)
    }

    init(_ activity: PullRequestNode, me: String) {
        let lastWords = (activity.recentThreads?.items ?? [])
            .filter { $0.isResolved == false }
            .compactMap { $0.latest?.items.last }
            .filter { Person.isSomeoneElse($0.author, than: me) }
        openCommentCount = lastWords.count
        commenters = lastWords.compactMap(\.author?.login).uniqued { $0 }
        commentsSince = lastWords.compactMap(\.time).min()
        remarks = Self.remarks(in: activity, me: me)
    }

    private static func remarks(in activity: PullRequestNode, me: String) -> [Remark] {
        let comments = activity.comments?.items ?? []
        let verdicts = activity.verdicts?.items ?? []
        let answeredAt = lastAnswer(in: activity, me: me) ?? .distantPast

        var verdictOf: [String: ActivityNode] = [:]
        for verdict in verdicts {
            if let login = verdict.author?.login { verdictOf[login.lowercased()] = verdict }
        }
        let reviews = (verdicts + (activity.latestReviews?.items ?? []))
            .filter { $0.note != nil && $0.state != .dismissed }
            // A reviewer's newest review can be in both lists.
            .uniqued { review -> String? in
                guard let login = review.author?.login, let time = review.time else { return nil }
                return "\(login.lowercased()) \(time.timeIntervalSince1970)"
            }

        return (comments + reviews)
            .compactMap { entry -> Remark? in
                guard Person.isSomeoneElse(entry.author, than: me), let author = entry.author?.login,
                      let time = entry.time, time > answeredAt else { return nil }
                var remark = Remark(author: author, date: time, text: entry.note, isApproval: entry.state == .approved)
                if let verdict = verdictOf[author.lowercased()], let decidedAt = verdict.time {
                    // Whatever someone said before their own verdict, the verdict settles.
                    if time < decidedAt { return nil }
                    // A comment right after approving is the same as a note in the approval:
                    // "hold it until the copy is final" counts, "thanks!" doesn't.
                    if verdict.state == .approved, entry.state == nil, let text = entry.note {
                        guard ReviewNote.asksForSomething(text) else { return nil }
                        remark.isApproval = true
                    }
                }
                return remark
            }
            .sorted { $0.date < $1.date }
    }

    private static func lastAnswer(in activity: PullRequestNode, me: String) -> Date? {
        let myComments = (activity.comments?.items ?? []).filter { Login.isSame($0.author?.login, as: me) }
        return (myComments.map(\.time) + [activity.lastChange, activity.viewerLatestReview?.submittedAt])
            .compactMap(\.self)
            .max()
    }
}
