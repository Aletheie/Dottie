import Foundation

nonisolated struct ItemLabel: Hashable, Sendable {
    var text: String
    var isAlert = false
}

nonisolated struct BoardItem: Identifiable, Hashable, Sendable {
    var id: String
    var kind: SectionKind
    var title: String
    var url: URL?
    var repo: String
    var number: Int
    /// For a mention, whoever wrote the newest unanswered mention.
    var author: String
    var since: Date
    var updatedAt: Date?
    var labels: [ItemLabel] = []
    var isLate = false
    var isDraft = false
    /// An issue with a pull request already open for it.
    var isInProgress = false
    /// Someone's words: the newest unanswered mention, or what a reviewer wrote.
    var quote: String?
    /// Why Dottie guesses that a "Maybe" item is waiting.
    var reason: String?
    var target = MergeTarget.standard
    /// An open release with the user's commits in it: a review nobody asked for by name.
    var carriesMyChanges = false
    /// Reviews and checks, where the query behind the item asks GitHub for them.
    var state: PRState?
    var isPinned = false
    var isKeptByPin = false

    var reference: String { "\(repo) #\(number)" }

    var mergesAfterParent: Bool { kind == .ready && target.isStacked }

    var isRelease: Bool { target.isRelease }

    var isUncertain: Bool { kind == .maybe }

    var isOwnPullRequest: Bool {
        state != nil && [.ready, .needsAuthor, .withReviewers, .drafts].contains(kind)
    }

    var waitsForTwoApprovals: Bool { (state?.approvalsWanted ?? 1) > 1 }

    /// The value stored when the item is hidden; the item reappears when it changes.
    var hideStamp: Date { updatedAt ?? .distantPast }

    func waitingText(now: Date) -> String {
        if isKeptByPin { return "pinned" }
        let age = Age.text(from: since, to: now)
        switch kind {
        case .reviewDirect, .reviewTeam, .mentions: return "waiting \(age)"
        case .needsAuthor where state?.needsOnlyAnswers == true: return "waiting \(age)"
        case .withReviewers: return "idle \(age)"
        default: return age
        }
    }

    func matches(filter: String) -> Bool {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let haystack = "\(title) \(repo) #\(number) \(author)"
        return haystack.localizedCaseInsensitiveContains(query)
    }
}
