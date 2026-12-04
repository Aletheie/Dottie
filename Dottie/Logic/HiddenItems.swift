import Foundation

nonisolated enum HiddenItems {
    // A mention or a guess has an id of its own, so hiding it doesn't hide
    // the same pull request in another list.
    static let mentionSuffix = ":mention"
    static let maybeSuffix = ":maybe"

    /// `hidden` maps an item id to the `updatedAt` the item had when it was hidden.
    /// An entry goes away when its item changed or left GitHub's results. It stays when this
    /// refresh may not have seen the item at all: the board is limited to some owners,
    /// the request behind that kind of item failed, or GitHub returned only part of the results.
    static func pruned(
        _ hidden: [String: Date],
        board: Board,
        scopeIsAll: Bool,
        mentionsLoaded: Bool,
        followUpsLoaded: Bool
    ) -> [String: Date] {
        func isCut(_ kind: SectionKind) -> Bool {
            board.section(kind).truncation != nil
        }
        let visible = Set(board.allItems.map(\.id))
        // A plain id doesn't say which list its item came from, so one cut list keeps them all.
        let anyOtherListCut = SectionKind.allCases.contains { $0 != .mentions && $0 != .maybe && isCut($0) }

        return hidden.filter { id, _ in
            if board.hiddenIDs.contains(id) { return true }
            if visible.contains(id) { return false }
            if !scopeIsAll { return true }
            if id.hasSuffix(mentionSuffix) { return !mentionsLoaded || isCut(.mentions) }
            if id.hasSuffix(maybeSuffix) { return !followUpsLoaded || isCut(.maybe) }
            return anyOtherListCut
        }
    }
}
