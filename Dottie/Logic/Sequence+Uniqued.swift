nonisolated extension Sequence {
    /// Drops elements without a key: GitHub returns an empty object for an item the token cannot see.
    func uniqued<Key: Hashable>(by key: (Element) -> Key?) -> [Element] {
        var seen = Set<Key>()
        return filter { element in
            guard let key = key(element) else { return false }
            return seen.insert(key).inserted
        }
    }
}
