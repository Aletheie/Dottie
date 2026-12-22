nonisolated extension Sequence {
    /// `sorted` doesn't promise to keep equal elements in their order, so the position breaks ties.
    func stablySorted(by comesFirst: (Element, Element) -> Bool) -> [Element] {
        enumerated()
            .sorted { left, right in
                if comesFirst(left.element, right.element) { return true }
                if comesFirst(right.element, left.element) { return false }
                return left.offset < right.offset
            }
            .map(\.element)
    }
}
