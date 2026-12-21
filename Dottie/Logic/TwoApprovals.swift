import Foundation

/// The user's own pull requests they marked to hold back until a second approval.
nonisolated enum TwoApprovals {
    /// Forgets the ones that are no longer open. Keeps them all when this refresh
    /// may not have seen every open pull request of the user's.
    static func pruned(_ ids: Set<String>, board: BoardData, scopeIsAll: Bool) -> Set<String> {
        guard scopeIsAll, let mine = board.mine, mine.total <= mine.items.count else { return ids }
        return ids.intersection(mine.items.compactMap(\.id))
    }
}
