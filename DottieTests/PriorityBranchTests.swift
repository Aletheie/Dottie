import Testing
@testable import Dottie

struct PriorityBranchTests {
    @Test(arguments: [
        ("Release/2026-12", "release/", true),
        ("feat/release/x", "release/", false),
        ("hotfix-12", " hotfix ", true),
        ("release/v1", "   ", false),
    ])
    func branchMatchesWhenItsNameStartsWithThePrefix(name: String, prefix: String, isMatch: Bool) {
        #expect(PriorityBranch.matches(name, prefix: prefix) == isMatch)
    }
}
