nonisolated enum TwoApprovals {
    /// An id missing from a limited or cut list may still belong to an open pull request.
    static func pruned(_ ids: Set<String>, board: BoardData, scopeIsAll: Bool) -> Set<String> {
        guard scopeIsAll, let mine = board.mine, mine.total <= mine.items.count else { return ids }
        return ids.intersection(mine.items.compactMap(\.id))
    }
}
