nonisolated enum DotDigits {
    static let columns = 5
    static let rows = 7

    struct Cell: Hashable, Sendable {
        var column: Int
        var row: Int
    }

    private static let glyphs: [[String]] = [
        [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
        [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
        [".###.", "#...#", "....#", "..##.", "....#", "#...#", ".###."],
        ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
        ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
        [".###.", "#...#", "#....", "####.", "#...#", "#...#", ".###."],
        ["#####", "....#", "...#.", "..#..", "..#..", "..#..", "..#.."],
        [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
        [".###.", "#...#", "#...#", ".####", "....#", "#...#", ".###."],
    ]

    static func cells(of digit: Int) -> [Cell] {
        guard glyphs.indices.contains(digit) else { return [] }
        var cells: [Cell] = []
        for (row, line) in glyphs[digit].enumerated() {
            for (column, mark) in line.enumerated() where mark == "#" {
                cells.append(Cell(column: column, row: row))
            }
        }
        return cells
    }

    static func digits(of value: Int) -> [Int] {
        String(value.magnitude).compactMap(\.wholeNumberValue)
    }
}
