/// The raw values are stored in pins and sent in notifications, so a renamed case keeps its old one.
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
        case .reviewDirect:
            """
            Someone asked you directly, or an open release has your changes in it. \
            Release branches first, then the longest wait.
            """
        case .mentions: "Someone mentioned you and you haven't commented, reviewed or reacted since."
        case .ready:
            """
            Approved, with no failing checks, no conflicts and no review comments left to answer. \
            A stacked PR waits for the one it builds on. \
            Right-click one to hold it back for a second approval.
            """
        case .needsAuthor: "Changes requested, failing checks, conflicts, or review comments you haven't answered."
        case .reviewTeam: "The request went to a team you're on. Anyone on it can take it."
        case .maybe:
            """
            Dottie isn't sure about these: an approval that came with a note, \
            or something that happened after your review or comment. \
            Hide the ones that don't need you.
            """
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

    /// Only in these two does someone wait for the user in person.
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
