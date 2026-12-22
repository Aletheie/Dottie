nonisolated enum ReleaseFinder {
    enum Standing: Hashable, Sendable {
        case needsReview
        /// It has more commits than Dottie reads, and the user's weren't among those read.
        case unsure
        case nothing
    }

    /// Where to look for open releases. The request asks only about the first few, so the repositories
    /// the user's changes landed in lately come before those where they have something open.
    static func repositories(from followUps: FollowUpsData) -> [String] {
        let nodes = (followUps.merged?.items ?? []) + (followUps.mine?.items ?? [])
        return nodes.compactMap { $0.repository?.nameWithOwner }.uniqued { $0.lowercased() }
    }

    /// GitHub matches the prefix anywhere in a branch name, so it is checked again here.
    static func releases(in data: ReleasesData, prefix: String) -> [PullRequestNode] {
        data.keys.sorted()
            .flatMap { data[$0]??.refs?.items ?? [] }
            .filter { PriorityBranch.matches($0.name, prefix: prefix) }
            .flatMap { $0.associatedPullRequests?.items ?? [] }
            .uniqued(by: \.id)
    }

    static func standing(of pr: PullRequestNode, me: String) -> Standing {
        guard !me.isEmpty, !Login.isSame(pr.author?.login, as: me), pr.viewerLatestReview?.state != .approved else {
            return .nothing
        }
        let commits = pr.commits?.items ?? []
        let mine = commits.contains { Login.isSame($0.commit?.author?.user?.login, as: me) }
        if mine { return .needsReview }
        return (pr.commits?.totalCount ?? 0) > commits.count ? .unsure : .nothing
    }
}
