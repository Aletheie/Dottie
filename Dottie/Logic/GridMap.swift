nonisolated struct GridMap<ID: Hashable & Sendable>: Sendable {
    enum Direction: Sendable {
        case left
        case right
        case up
        case down
    }

    private(set) var rows: [[ID]] = []

    mutating func add(_ ids: [ID], columns: Int) {
        let width = max(columns, 1)
        var start = 0
        while start < ids.count {
            rows.append(Array(ids[start..<min(start + width, ids.count)]))
            start += width
        }
    }

    func neighbor(of id: ID?, moving direction: Direction) -> ID? {
        guard let id, let place = place(of: id) else { return rows.first?.first }
        let row = rows[place.row]

        switch direction {
        case .left:
            if place.column > 0 { return row[place.column - 1] }
            return place.row > 0 ? rows[place.row - 1].last : id
        case .right:
            if place.column + 1 < row.count { return row[place.column + 1] }
            return place.row + 1 < rows.count ? rows[place.row + 1].first : id
        case .up:
            guard place.row > 0 else { return id }
            let above = rows[place.row - 1]
            return above[min(place.column, above.count - 1)]
        case .down:
            guard place.row + 1 < rows.count else { return id }
            let below = rows[place.row + 1]
            return below[min(place.column, below.count - 1)]
        }
    }

    private func place(of id: ID) -> (row: Int, column: Int)? {
        for (row, ids) in rows.enumerated() {
            if let column = ids.firstIndex(of: id) { return (row, column) }
        }
        return nil
    }
}
