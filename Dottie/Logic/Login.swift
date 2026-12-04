import Foundation

nonisolated enum Login {
    /// The name GitHub shows for an account that was deleted.
    static let ghost = "ghost"

    /// GitHub logins compare without case. An empty `me` is nobody: the viewer isn't known yet.
    static func isSame(_ login: String?, as me: String) -> Bool {
        guard let login, !me.isEmpty else { return false }
        return login.caseInsensitiveCompare(me) == .orderedSame
    }
}
