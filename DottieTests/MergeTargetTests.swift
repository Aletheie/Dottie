import Foundation
import Testing
@testable import Dottie

@Suite("Merge targets")
struct MergeTargetTests {
    private func target(_ pr: PullRequestNode) -> MergeTarget {
        MergeTarget(pr, priorityBranchPrefix: PriorityBranch.defaultPrefix)
    }

    @Test(arguments: [
        ("release/v3.3.0", "release/", true),
        ("Release/2026-12", "release/", true),
        ("release/", "release/", true),
        ("release-notes-fix", "release/", false),
        ("feat/release/x", "release/", false),
        ("hotfix-12", " hotfix ", true),
        ("release/v1", "", false),
        ("release/v1", "   ", false),
    ])
    func highPriorityBranchIsAPrefixAndTheRestIsIgnored(name: String, prefix: String, expected: Bool) {
        #expect(PriorityBranch.matches(name, prefix: prefix) == expected)
        #expect(!PriorityBranch.matches(nil, prefix: prefix))
    }

    @Test func defaultBranchIsNothingSpecial() {
        #expect(target(Fixtures.pr("P", number: 1, base: "main")) == .standard)
        // GitHub can leave the branch names out.
        #expect(target(Fixtures.pr("P", number: 1)) == .standard)
    }

    @Test func unknownDefaultBranchSaysNothing() {
        var pr = Fixtures.pr("P", number: 1, base: "release/1.0", stackedOn: 7)
        pr.repository = RepositoryRef(nameWithOwner: "acme/app")
        #expect(target(pr) == .standard)
    }

    @Test func releaseStackedAndOtherBranches() {
        #expect(target(Fixtures.pr("P", number: 1, base: "release/1.0")) == .intoRelease("release/1.0"))
        // A release branch stays one even while it has its own pull request open.
        #expect(target(Fixtures.pr("P", number: 1, base: "release/1.0", stackedOn: 9)) == .intoRelease("release/1.0"))
        #expect(target(Fixtures.pr("P", number: 1, base: "feat/menu", stackedOn: 7)) == .stacked(on: 7))
        #expect(target(Fixtures.pr("P", number: 1, base: "release-notes-fix", stackedOn: 7)) == .stacked(on: 7))
        #expect(target(Fixtures.pr("P", number: 1, base: "feat/menu")) == .branch("feat/menu"))
        #expect(target(Fixtures.pr("P", number: 1, base: "production")) == .branch("production"))
    }

    @Test func pullRequestOutOfAReleaseBranchIsTheRelease() {
        let release = Fixtures.pr("P", number: 1, head: "release/v2.8.0", base: "production")
        #expect(target(release) == .fromRelease("release/v2.8.0"))
        #expect(target(release).isRelease)
        #expect(target(release).label(readyToMerge: false) == "release")
        // Known even when GitHub leaves the default branch out.
        var bare = release
        bare.repository = RepositoryRef(nameWithOwner: "acme/app")
        #expect(target(bare) == .fromRelease("release/v2.8.0"))
    }

    @Test func theBranchIsWhateverTheUserSetUp() {
        let hotfix = Fixtures.pr("P", number: 1, base: "hotfix/12")
        #expect(target(hotfix) == .branch("hotfix/12"))
        #expect(MergeTarget(hotfix, priorityBranchPrefix: "hotfix/") == .intoRelease("hotfix/12"))
        // Empty turns the idea off.
        let release = Fixtures.pr("P", number: 1, head: "release/v2", base: "release/v1")
        #expect(MergeTarget(release, priorityBranchPrefix: "") == .branch("release/v1"))
    }

    @Test func fieldsDecodeFromGitHubsShape() throws {
        let json = """
        {"id": "P", "number": 32355, "baseRefName": "feat/menu", "mergeStateStatus": "CLEAN", "isInMergeQueue": false,
         "repository": {"nameWithOwner": "acme/app", "defaultBranchRef": {"name": "develop"}},
         "baseRef": {"associatedPullRequests": {"nodes": [null, {"number": 32243}]}}}
        """
        let pr = try GitHubJSON.makeDecoder().decode(PullRequestNode.self, from: Data(json.utf8))
        #expect(target(pr) == .stacked(on: 32243))

        let deleted = try GitHubJSON.makeDecoder().decode(PullRequestNode.self, from: Data("""
        {"id": "P", "baseRefName": "feat/gone", "baseRef": null,
         "repository": {"nameWithOwner": "acme/app", "defaultBranchRef": {"name": "develop"}}}
        """.utf8))
        #expect(target(deleted) == .branch("feat/gone"))
    }
}

@Suite("Stacked and release pull requests")
struct StackedAndReleaseTests {
    private func makeBoard(direct: [PullRequestNode] = [], anyone: [PullRequestNode] = [], mine: [PullRequestNode]) -> Board {
        BoardBuilder.build(
            board: Fixtures.boardData(direct: direct, anyone: anyone, mine: mine, assigned: [], created: []),
            mentions: nil,
            now: Fixtures.now
        )
    }

    private let parent = Fixtures.pr("P1", number: 1, decision: .approved, checks: "SUCCESS", base: "main")
    private let child = Fixtures.pr(
        "P2", number: 2, decision: .approved, checks: "SUCCESS", base: "feat/menu", stackedOn: 1
    )

    @Test func stackedPullRequestWaitsForTheOneUnderIt() throws {
        // GitHub lists the newer, stacked one first.
        let board = makeBoard(mine: [child, parent])
        #expect(board.ids(in: .ready) == ["P1", "P2"])

        let stacked = try #require(board.item(withID: "P2"))
        #expect(stacked.mergesAfterParent)
        #expect(stacked.labelTexts == ["merge after #1", "approved", "checks passed"])
        #expect(board.item(withID: "P1")?.mergesAfterParent == false)

        #expect(board.picks.map(\.item.id) == ["P1"])
        #expect(board.count(for: .ready) == 1)
        #expect(board.waitingCount == 1)
    }

    @Test func aTallStackReadsFromTheBottomUp() {
        let third = Fixtures.pr("P3", number: 3, decision: .approved, checks: "SUCCESS", base: "feat/more", stackedOn: 2)
        // On someone else's pull request: one step up, as far as my own stack goes.
        let aside = Fixtures.pr("P9", number: 9, decision: .approved, checks: "SUCCESS", base: "feat/theirs", stackedOn: 500)
        let board = makeBoard(mine: [third, aside, child, parent])
        #expect(board.ids(in: .ready) == ["P1", "P9", "P2", "P3"])
        #expect(board.item(withID: "P3")?.labelTexts.first == "merge after #2")
        #expect(board.count(for: .ready) == 1)
    }

    @Test func stackedPullRequestElsewhereJustSaysSo() {
        let stuck = Fixtures.pr("P3", number: 3, decision: .changesRequested, base: "feat/menu", stackedOn: 1)
        let board = makeBoard(mine: [stuck])
        #expect(board.item(withID: "P3")?.kind == .needsAuthor)
        #expect(board.item(withID: "P3")?.labelTexts == ["stacked on #1", "changes requested"])
        #expect(board.item(withID: "P3")?.mergesAfterParent == false)
        #expect(board.waitingCount == 1)
    }

    @Test func branchWithoutAPullRequestOfItsOwnIsNamed() {
        let odd = Fixtures.pr("P4", number: 4, decision: .approved, checks: "SUCCESS", base: "feat/gone")
        let board = makeBoard(mine: [odd])
        #expect(board.item(withID: "P4")?.labelTexts == ["into feat/gone", "approved", "checks passed"])
        #expect(board.picks.first?.reason == "Approved and checks passed. Merges into feat/gone.")
    }

    @Test func releaseBranchComesFirstEverywhere() {
        let old = Fixtures.pr("OLD", number: 30, author: "carol", created: Fixtures.ago(days: 40))
        let hotfix = Fixtures.pr("HOT", number: 31, author: "dave", base: "release/2.8", created: Fixtures.ago(hours: 2))
        let mineReady = Fixtures.pr("M", number: 32, decision: .approved, checks: "SUCCESS")
        let mineRelease = Fixtures.pr("MR", number: 33, decision: .changesRequested, base: "release/2.8")
        let board = makeBoard(direct: [old, hotfix], anyone: [old, hotfix], mine: [mineReady, mineRelease])

        #expect(board.ids(in: .reviewDirect) == ["HOT", "OLD"])
        #expect(board.item(withID: "HOT")?.labelTexts == ["into release/2.8"])

        #expect(board.picks.map(\.item.id) == ["HOT", "MR", "OLD", "M"])
        // Two hours of waiting add half a point to the newer request.
        #expect(board.picks.map(\.score) == [180.5, 180, 120, 95])
        #expect(board.picks[0].reason == "Goes into release/2.8. dave has been waiting 2 h.")
        #expect(board.picks[1].reason == "Goes into release/2.8. Changes requested.")
    }

    @Test func teamRequestForAReleaseStillOutranksOrdinaryWork() {
        let hotfix = Fixtures.pr(
            "HOT", number: 31, author: "dave", base: "release/2.8", requests: [(login: nil, at: Fixtures.ago(hours: 1))]
        )
        let mineReady = Fixtures.pr("M", number: 32, decision: .approved, checks: "SUCCESS")
        let board = makeBoard(anyone: [hotfix], mine: [mineReady])
        #expect(board.picks.map(\.item.id) == ["HOT", "M"])
        #expect(board.picks.first?.verb == "Take a look")
    }

    @Test func openThreadsReplaceJustHitMerge() {
        let one = Fixtures.pr("T1", number: 40, decision: .approved, checks: "SUCCESS", unresolved: 1)
        let many = Fixtures.pr("T6", number: 41, decision: .approved, unresolved: 6)
        let reasons = makeBoard(mine: [one, many]).picks.map(\.reason)
        #expect(reasons == [
            "Approved and checks passed. 1 thread is still open.",
            "Approved. 6 threads are still open.",
        ])
    }

    @Test func mergeQueueAndBranchRulesKeepItOutOfReady() {
        var queued = Fixtures.pr("Q", number: 50, decision: .approved, checks: "SUCCESS")
        queued.isInMergeQueue = true
        let blocked = Fixtures.pr("B", number: 51, decision: .approved, checks: "SUCCESS", mergeState: "BLOCKED")
        let behind = Fixtures.pr("H", number: 52, decision: .approved, checks: "SUCCESS", mergeState: "BEHIND")
        let board = makeBoard(mine: [queued, blocked, behind])

        #expect(board.ids(in: .ready) == ["H"])
        #expect(board.item(withID: "Q")?.labelTexts == ["in the merge queue"])
        #expect(board.item(withID: "B")?.labelTexts == ["approved, blocked by a branch rule"])
        #expect(board.item(withID: "H")?.labelTexts == ["approved", "checks passed", "branch out of date"])
        #expect(board.picks.map(\.reason) == ["Approved and checks passed. Update the branch, then merge."])
    }

    @Test func draftSaysWhenItConflicts() {
        let draft = Fixtures.pr("D", number: 60, mergeable: "CONFLICTING", draft: true)
        #expect(makeBoard(mine: [draft]).item(withID: "D")?.labels == [ItemLabel(text: "conflicts", isAlert: true)])
    }
}
