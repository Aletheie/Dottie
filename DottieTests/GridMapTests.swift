import Testing
@testable import Dottie

@Suite("Card grid")
struct GridMapTests {
    /// A wide card on top, five cards in rows of two, then two more.
    static let map: GridMap<String> = {
        var map = GridMap<String>()
        map.add(["lead"], columns: 1)
        map.add(["a", "b", "c", "d", "e"], columns: 2)
        map.add(["x", "y"], columns: 2)
        return map
    }()

    @Test func groupsStartNewRows() {
        #expect(Self.map.rows == [["lead"], ["a", "b"], ["c", "d"], ["e"], ["x", "y"]])
    }

    @Test func nothingSelectedStartsAtTheFirstCard() {
        #expect(Self.map.neighbor(of: nil, moving: .down) == "lead")
        #expect(Self.map.neighbor(of: "gone", moving: .left) == "lead")
        #expect(GridMap<String>().neighbor(of: nil, moving: .down) == nil)
    }

    static let moves: [(from: String, move: GridMap<String>.Direction, to: String)] = [
        // Left and right follow the reading order, across rows.
        (from: "a", move: .right, to: "b"),
        (from: "b", move: .right, to: "c"),
        (from: "c", move: .left, to: "b"),
        (from: "a", move: .left, to: "lead"),
        (from: "e", move: .right, to: "x"),
        // Up and down keep the column, as far as the row has one.
        (from: "lead", move: .down, to: "a"),
        (from: "b", move: .up, to: "lead"),
        (from: "b", move: .down, to: "d"),
        (from: "d", move: .down, to: "e"),
        (from: "e", move: .down, to: "x"),
        (from: "y", move: .up, to: "e"),
        // At an edge the selection stays.
        (from: "lead", move: .up, to: "lead"),
        (from: "lead", move: .left, to: "lead"),
        (from: "y", move: .right, to: "y"),
        (from: "x", move: .down, to: "x"),
    ]

    @Test(arguments: moves)
    func arrowKeysMoveTheSelection(from: String, move: GridMap<String>.Direction, to: String) {
        #expect(Self.map.neighbor(of: from, moving: move) == to)
    }

    @Test func aColumnCountBelowOneIsOneColumn() {
        var map = GridMap<String>()
        map.add(["a", "b"], columns: 0)
        #expect(map.rows == [["a"], ["b"]])
    }
}
