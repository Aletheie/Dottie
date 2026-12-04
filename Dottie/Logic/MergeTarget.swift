import Foundation

nonisolated enum PriorityBranch {
    static let standard = "release/"

    static func tidy(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func matches(_ branch: String?, prefix: String) -> Bool {
        let prefix = tidy(prefix)
        guard let branch, !prefix.isEmpty else { return false }
        return branch.lowercased().hasPrefix(prefix.lowercased())
    }
}

nonisolated enum MergeTarget: Hashable, Sendable {
    case standard
    /// It merges into a high-priority branch.
    case release(String)
    /// It comes out of a high-priority branch: the release itself, on its way out.
    case releaseOut(String)
    case stacked(on: Int)
    case branch(String)

    init(_ pr: PullRequestNode, priority prefix: String) {
        if let head = pr.headRefName, PriorityBranch.matches(head, prefix: prefix) {
            self = .releaseOut(head)
            return
        }
        // Without both names there is nothing to compare, so nothing to say.
        guard let base = pr.baseRefName, !base.isEmpty,
              let main = pr.repository?.defaultBranchRef?.name, base != main else {
            self = .standard
            return
        }
        if PriorityBranch.matches(base, prefix: prefix) {
            self = .release(base)
        } else if let parent = pr.baseRef?.associatedPullRequests?.items.compactMap(\.number).first {
            self = .stacked(on: parent)
        } else {
            self = .branch(base)
        }
    }

    var isRelease: Bool {
        switch self {
        case .release, .releaseOut: true
        default: false
        }
    }

    var isStacked: Bool {
        if case .stacked = self { return true }
        return false
    }

    func label(readyToMerge: Bool) -> String? {
        switch self {
        case .standard: nil
        case .release(let branch), .branch(let branch): "into \(branch)"
        case .releaseOut: "release"
        case .stacked(let parent): readyToMerge ? "merge after #\(parent)" : "stacked on #\(parent)"
        }
    }
}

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
        return Array(names.prefix(Queries.releaseRepositoryLimit))
    }

    /// GitHub matches the prefix anywhere in a branch name, so it is checked again here.
    static func pulls(in data: ReleasesData, prefix: String) -> [PullRequestNode] {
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
        let mine = commits.contains { commit in
            (commit.commit?.authors?.items ?? []).contains { Login.isSame($0.user?.login, as: me) }
        }
        if mine { return .needsReview }
        return (pr.commits?.totalCount ?? 0) > commits.count ? .unsure : .nothing
    }
}
