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
        return glyphs[digit].enumerated().flatMap { row, line in
            line.enumerated().filter { $0.element == "#" }.map { Cell(column: $0.offset, row: row) }
        }
    }

    static func digits(of value: Int) -> [Int] {
        String(value.magnitude).compactMap(\.wholeNumberValue)
    }
}
