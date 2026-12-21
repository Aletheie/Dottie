nonisolated enum ReleaseFinder {
    enum Standing: Hashable, Sendable {
        case needsReview
        /// It has more commits than Dottie reads, and the user's weren't among those read.
        case unsure
        case nothing
    }

    /// Where to look for open releases, in one request for all of them: first the repositories
    /// the user's changes landed in lately, then those where they have something open.
    static func repositories(from followUps: FollowUpsData) -> [String] {
        let nodes = (followUps.merged?.items ?? []) + (followUps.mine?.items ?? [])
        var seen = Set<String>()
        let names = nodes.compactMap { $0.repository?.nameWithOwner }.filter { seen.insert($0.lowercased()).inserted }
        return Array(names.prefix(GraphQLDocuments.releaseRepositoryLimit))
    }

    /// GitHub matches the prefix anywhere in a branch name, so it is checked again here.
    static func releases(in data: ReleasesData, prefix: String) -> [PullRequestNode] {
        var seen = Set<String>()
        var result: [PullRequestNode] = []
        for key in data.keys.sorted() {
            for branch in data[key]??.refs?.items ?? [] where PriorityBranch.matches(branch.name, prefix: prefix) {
                for pr in branch.associatedPullRequests?.items ?? [] {
                    guard let id = pr.id, !id.isEmpty, seen.insert(id).inserted else { continue }
                    result.append(pr)
                }
            }
        }
        return result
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
