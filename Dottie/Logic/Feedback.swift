import Foundation

/// What reviewers left on one of the user's own pull requests that the user hasn't answered.
nonisolated struct Feedback: Hashable, Sendable {
    struct Remark: Hashable, Sendable {
        var author: String
        var date: Date
        /// A short excerpt of what they wrote, where there were words to read.
        var text: String?
        var isApproval = false
    }

    /// Open review threads where a reviewer has the last word. A push doesn't settle these,
    /// only an answer or resolving the thread does.
    var openCommentCount = 0
    var commenters: [String] = []
    var commentsSince: Date?
    /// Comments and reviews with something to say, newer than the user's last change or reply.
    /// Oldest first.
    var remarks: [Remark] = []

    /// The newest approval that came with a request, if the user hasn't reacted since.
    var approvalNote: Remark? {
        remarks.last(where: \.isApproval)
    }

    /// - Parameter activity: the pull request as the follow-ups query returns it.
    init(_ activity: PullRequestNode, me: String) {
        let lastWords = (activity.recentThreads?.items ?? [])
            .filter { $0.isResolved == false }
            .compactMap { $0.latest?.items.last }
            .filter { Person.isSomeoneElse($0.author, than: me) }
        openCommentCount = lastWords.count
        commentsSince = lastWords.compactMap(\.time).min()
        for login in lastWords.compactMap(\.author?.login) where !commenters.contains(login) {
            commenters.append(login)
        }

        let comments = activity.comments?.items ?? []
        let myComment = comments.filter { Login.isSame($0.author?.login, as: me) }.compactMap(\.time).max()
        let answered = [activity.lastChange, myComment, activity.viewerLatestReview?.submittedAt]
            .compactMap(\.self)
            .max() ?? .distantPast

        let verdicts = activity.verdicts?.items ?? []
        var verdictOf: [String: ActivityNode] = [:]
        for verdict in verdicts {
            if let login = verdict.author?.login { verdictOf[login.lowercased()] = verdict }
        }
        // A reviewer's newest review can be in both lists.
        var seen = Set<String>()
        let reviews = (verdicts + (activity.latestReviews?.items ?? [])).filter { review in
            guard review.note != nil, review.state != .dismissed,
                  let login = review.author?.login, let time = review.time else { return false }
            return seen.insert("\(login.lowercased()) \(time.timeIntervalSince1970)").inserted
        }

        remarks = (comments + reviews)
            .compactMap { entry -> Remark? in
                guard Person.isSomeoneElse(entry.author, than: me), let author = entry.author?.login,
                      let time = entry.time, time > answered else { return nil }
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
}

nonisolated enum Person {
    /// Bots talk a lot and rarely wait for an answer.
    static func isSomeoneElse(_ author: ActorRef?, than me: String) -> Bool {
        guard let author, let login = author.login else { return false }
        return !author.isBot && !Login.isSame(login, as: me)
    }

    /// "bob", "bob and carol", "bob, carol and others".
    static func list(of names: [String]) -> String {
        switch names.count {
        case 0: "someone"
        case 1: names[0]
        case 2: "\(names[0]) and \(names[1])"
        default: "\(names[0]), \(names[1]) and others"
        }
    }
}
