import Foundation

nonisolated enum PriorityBranch {
    static let defaultPrefix = "release/"

    static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func matches(_ branch: String?, prefix: String) -> Bool {
        let prefix = normalized(prefix)
        guard let branch, !prefix.isEmpty else { return false }
        return branch.lowercased().hasPrefix(prefix.lowercased())
    }
}
