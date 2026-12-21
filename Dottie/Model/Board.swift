import Foundation

nonisolated enum SectionKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case start = "start"
    case reviewDirect = "reviewDirect"
    case mentions = "mentions"
    case ready = "ready"
    case needsAuthor = "fix"
    case reviewTeam = "reviewTeam"
    case maybe = "maybe"
    case withReviewers = "waiting"
    case drafts = "drafts"
    case assigned = "assigned"
    case created = "created"

    var id: String { rawValue }

    var sidebarTitle: String {
        switch self {
        case .start: "Start here"
        case .reviewDirect: "Your reviews"
        case .mentions: "Mentions"
        case .ready: "Ready to merge"
        case .needsAuthor: "Needs you"
        case .reviewTeam: "Team reviews"
        case .maybe: "Maybe"
        case .withReviewers: "With reviewers"
        case .drafts: "Drafts"
        case .assigned: "Assigned to you"
        case .created: "Created by you"
        }
    }

    var heading: String {
        switch self {
        case .start: "Start here"
        case .reviewDirect: "Waiting for your review"
        case .mentions: "Unanswered mentions"
        case .ready: "Ready to merge"
        case .needsAuthor: "Your PRs that need you"
        case .reviewTeam: "Team review requests"
        case .maybe: "Maybe waiting on you"
        case .withReviewers: "Your PRs with reviewers"
        case .drafts: "Your drafts"
        case .assigned: "Assigned to you"
        case .created: "Issues you created"
        }
    }

    var hint: String? {
        switch self {
        case .start, .drafts, .assigned: nil
        case .reviewDirect: "Someone asked you directly, or an open release has your changes in it. Release branches first, then the longest wait."
        case .mentions: "Someone mentioned you and you haven't commented, reviewed or reacted since."
        case .ready: "Approved, with no failing checks, no conflicts and no review comments left to answer. A stacked PR waits for the one it builds on. Right-click one to hold it back for a second approval."
        case .needsAuthor: "Changes requested, failing checks, conflicts, or review comments you haven't answered."
        case .reviewTeam: "The request went to a team you're on. Anyone on it can take it."
        case .maybe: "Dottie isn't sure about these: an approval that came with a note, or something that happened after your review or comment. Hide the ones that don't need you."
        case .withReviewers: "Waiting for a review or for checks to finish. Longest idle on top."
        case .created: "Not counting the ones also assigned to you."
        }
    }

    var emptyText: String {
        switch self {
        case .start: "All clear."
        case .reviewDirect: "Nobody is waiting on you."
        case .mentions: "You've answered every mention."
        case .ready: "Nothing is ready to merge."
        case .needsAuthor: "None of your PRs is stuck on you."
        case .reviewTeam: "No team requests."
        case .maybe: "Nothing to guess about."
        case .withReviewers: "None of your PRs is waiting for review."
        case .drafts: "No drafts."
        case .assigned: "Nothing open is assigned to you."
        case .created: "No other open issues from you."
        }
    }

    var countsAsWaiting: Bool {
        switch self {
        case .reviewDirect, .mentions, .ready, .needsAuthor: true
        default: false
        }
    }

    /// Where someone waits for the user in person, so a long wait is marked late.
    var marksLate: Bool {
        self == .reviewDirect || self == .mentions
    }
}

nonisolated enum SectionGroup: String, CaseIterable, Sendable, Identifiable {
    case yourMove
    case theirMove
    case issues

    var id: String { rawValue }

    var title: String {
        switch self {
        case .yourMove: "Your move"
        case .theirMove: "Their move"
        case .issues: "Issues"
        }
    }

    var sections: [SectionKind] {
        switch self {
        case .yourMove: [.reviewDirect, .mentions, .ready, .needsAuthor, .reviewTeam, .maybe]
        case .theirMove: [.withReviewers, .drafts]
        case .issues: [.assigned, .created]
        }
    }
}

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
    /// Pinned, and only the pin keeps it in this list: GitHub's answers no longer put it here.
    var isKept = false

    var reference: String { "\(repo) #\(number)" }

    /// Approved and green, but the pull request it's stacked on has to merge first.
    var isQueued: Bool { kind == .ready && target.isStacked }

    var isRelease: Bool { target.isRelease }

    var isUncertain: Bool { kind == .maybe }

    /// One of the user's own pull requests, in whichever of their lists it sits.
    var isOwnPull: Bool {
        state != nil && [.ready, .needsAuthor, .withReviewers, .drafts].contains(kind)
    }

    var waitsForTwoApprovals: Bool { (state?.approvalsWanted ?? 1) > 1 }

    /// The value stored when the item is hidden; the item reappears when it changes.
    var hideStamp: Date { updatedAt ?? .distantPast }

    func waitingText(now: Date) -> String {
        if isKept { return "pinned" }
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

nonisolated struct Truncation: Codable, Hashable, Sendable {
    var shown: Int
    var total: Int

    init?(shown: Int, total: Int?) {
        guard let total, total > shown else { return nil }
        self.shown = shown
        self.total = total
    }

    /// Some lists are picked out of what a search returned, so their own length says nothing
    /// about how much of the search was read. Those name the search instead.
    func note(for kind: SectionKind) -> String {
        switch kind {
        case .ready, .needsAuthor, .withReviewers, .drafts:
            "Dottie read the \(shown) most recently updated of your \(total) open pull requests. Others may be missing here."
        case .mentions:
            "Dottie read the \(shown) most recently updated of \(total) conversations that mention you. Others may be missing here."
        // The searches behind the guesses overlap, so their sum isn't a number worth showing.
        case .maybe:
            "Dottie read only the most recently updated conversations you took part in. Others may be missing here."
        default:
            "Showing the first \(shown) of \(total)."
        }
    }
}

nonisolated struct BoardSection: Hashable, Sendable {
    var items: [BoardItem] = []
    var truncation: Truncation?
}

nonisolated struct Pick: Identifiable, Hashable, Sendable {
    var item: BoardItem
    var score: Double
    var verb: String
    var reason: String

    var id: String { item.id }
}

nonisolated struct Board: Hashable, Sendable {
    var login = ""
    var sections: [SectionKind: BoardSection] = [:]
    var picks: [Pick] = []
    var waitingCount = 0
    var hiddenIDs: Set<String> = []
    /// Owners of the repositories on the board, a fallback for the organization list.
    var ownerLogins: [String] = []

    static let empty = Board()
    private static let maybePreviewLimit = 3

    var hiddenCount: Int { hiddenIDs.count }

    func section(_ kind: SectionKind) -> BoardSection {
        sections[kind] ?? BoardSection()
    }

    func items(in kind: SectionKind) -> [BoardItem] {
        section(kind).items
    }

    var allItems: [BoardItem] {
        SectionKind.allCases.flatMap { items(in: $0) }
    }

    func item(withID id: String) -> BoardItem? {
        allItems.first { $0.id == id }
    }

    /// The repository most of the board is about, which is where a bare "#123" in a note most likely points.
    var commonRepository: String? {
        let counts = Dictionary(allItems.map { ($0.repo, 1) }, uniquingKeysWith: +)
        return counts.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    /// A stacked pull request that waits for another one isn't counted until its turn comes.
    func countedItems(in kind: SectionKind) -> [BoardItem] {
        items(in: kind).filter { !$0.isQueued && !$0.isKept }
    }

    func count(for kind: SectionKind) -> Int {
        kind == .start ? waitingCount : countedItems(in: kind).count
    }

    var maybePreview: [BoardItem] {
        Array(items(in: .maybe).prefix(Self.maybePreviewLimit))
    }

    var startSummary: String? {
        guard waitingCount == 0, !picks.isEmpty else { return nil }
        return "Nobody is waiting on you directly. You could pick up one of these."
    }
}
