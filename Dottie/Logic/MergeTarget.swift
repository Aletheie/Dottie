nonisolated enum MergeTarget: Hashable, Sendable {
    case standard
    case intoRelease(String)
    /// It comes out of a high-priority branch: the release itself, on its way out.
    case fromRelease(String)
    case stacked(on: Int)
    case branch(String)

    init(_ pr: PullRequestNode, priorityBranchPrefix prefix: String) {
        if let head = pr.headRefName, PriorityBranch.matches(head, prefix: prefix) {
            self = .fromRelease(head)
            return
        }
        // Without both names there is nothing to compare, so nothing to say.
        guard let base = pr.baseRefName, !base.isEmpty,
              let main = pr.repository?.defaultBranchRef?.name, base != main else {
            self = .standard
            return
        }
        if PriorityBranch.matches(base, prefix: prefix) {
            self = .intoRelease(base)
        } else if let parent = pr.baseRef?.associatedPullRequests?.items.compactMap(\.number).first {
            self = .stacked(on: parent)
        } else {
            self = .branch(base)
        }
    }

    var isRelease: Bool {
        switch self {
        case .intoRelease, .fromRelease: true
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
        case .intoRelease(let branch), .branch(let branch): "into \(branch)"
        case .fromRelease: "release"
        case .stacked(let parent): readyToMerge ? "merge after #\(parent)" : "stacked on #\(parent)"
        }
    }
}
