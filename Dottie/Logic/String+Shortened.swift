import Foundation

nonisolated extension String {
    func shortened(to limit: Int) -> String {
        guard count > limit else { return self }
        return prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…"
    }
}
