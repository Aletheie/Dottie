import Foundation

nonisolated extension String {
    /// At most `limit` characters, the last of them an ellipsis when something was cut.
    func shortened(to limit: Int) -> String {
        guard count > limit else { return self }
        return prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…"
    }
}
