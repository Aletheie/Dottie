import Testing
@testable import Dottie

struct DotDigitsTests {
    @Test(arguments: [(0, [0]), (120, [1, 2, 0])])
    func numbersAreSetDigitByDigit(value: Int, digits: [Int]) {
        #expect(DotDigits.digits(of: value) == digits)
    }

    @Test func aDigitIsMadeOfItsLitDots() {
        typealias Cell = DotDigits.Cell
        #expect(Set(DotDigits.cells(of: 1)) == [
            Cell(column: 2, row: 0),
            Cell(column: 1, row: 1), Cell(column: 2, row: 1),
            Cell(column: 2, row: 2),
            Cell(column: 2, row: 3),
            Cell(column: 2, row: 4),
            Cell(column: 2, row: 5),
            Cell(column: 1, row: 6), Cell(column: 2, row: 6), Cell(column: 3, row: 6),
        ])
    }
}
