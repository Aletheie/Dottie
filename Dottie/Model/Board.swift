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

nonisolated struct RankedPick: Identifiable, Hashable, Sendable {
    var rank: Int
    var pick: Pick

    var id: String { pick.id }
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
    var mostCommonRepository: String? {
        let counts = Dictionary(allItems.map { ($0.repo, 1) }, uniquingKeysWith: +)
        return counts.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    /// A stacked pull request that waits for another one isn't counted until its turn comes.
    func countedItems(in kind: SectionKind) -> [BoardItem] {
        items(in: kind).filter { !$0.mergesAfterParent && !$0.isKeptByPin }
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
