import Testing
@testable import Dottie

struct MergeTargetTests {
    private static let unknownDefault = RepositoryRef(nameWithOwner: "acme/app")

    private static func pr(
        from head: String? = nil,
        into base: String? = nil,
        stackedOn parent: Int? = nil,
        defaultBranchIsKnown: Bool = true
    ) -> PullRequestNode {
        var pr = Fixtures.pr("P", number: 1, head: head, base: base, stackedOn: parent)
        if !defaultBranchIsKnown { pr.repository = unknownDefault }
        return pr
    }

    private static let targets: [(pr: PullRequestNode, prefix: String, target: MergeTarget)] = [
        (pr(into: "main"), "release/", .standard),
        // GitHub can leave the branch names out.
        (pr(), "release/", .standard),
        (pr(into: "release/1.0", stackedOn: 7, defaultBranchIsKnown: false), "release/", .standard),
        // A release branch stays one even while it has its own pull request open.
        (pr(into: "release/1.0", stackedOn: 9), "release/", .intoRelease("release/1.0")),
        (pr(into: "feat/menu", stackedOn: 7), "release/", .stacked(on: 7)),
        (pr(into: "feat/menu"), "release/", .branch("feat/menu")),
        (pr(from: "release/v2", into: "production"), "release/", .fromRelease),
        (pr(from: "release/v2", into: "production", defaultBranchIsKnown: false), "release/", .fromRelease),
        (pr(into: "hotfix/12"), "hotfix/", .intoRelease("hotfix/12")),
        (pr(from: "release/v2", into: "release/v1"), "", .branch("release/v1")),
    ]

    @Test(arguments: targets)
    func branchesDecideTheMergeTarget(pr: PullRequestNode, prefix: String, target: MergeTarget) {
        #expect(MergeTarget(pr, priorityBranchPrefix: prefix) == target)
    }
}
