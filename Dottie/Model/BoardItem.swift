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
    var author: String
    var since: Date
    var updatedAt: Date?
    var labels: [ItemLabel] = []
    var isLate = false
    var isDraft = false
    var isInProgress = false
    var quote: String?
    var reason: String?
    var target = MergeTarget.standard
    var carriesMyChanges = false
    /// nil where the query behind the item doesn't ask GitHub for reviews and checks.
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

    /// A hidden item reappears when this changes.
    var hideStamp: Date { updatedAt ?? .distantPast }

    func waitingText(now: Date) -> String {
        if isKeptByPin { return "pinned" }
        let age = Age.text(from: since, to: now)
        switch kind {
        case .reviewDirect, .reviewTeam, .mentions: return "waiting \(age)"
        case .needsAuthor where state?.needsOnlyAnswers == true: return "waiting \(age)"
        case .withReviewers: return "idle \(age)"
        case .start, .ready, .needsAuthor, .maybe, .drafts, .assigned, .created: return age
        }
    }

    func matches(filter: String) -> Bool {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        let haystack = "\(title) \(repo) #\(number) \(author)"
        return haystack.localizedCaseInsensitiveContains(query)
    }
}
