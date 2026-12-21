import Foundation

nonisolated enum GitHubError: Error, Hashable, Sendable {
    case cliMissing
    case notSignedIn
    case timeout
    case rateLimited
    case api(String)

    var title: String {
        switch self {
        case .cliMissing: "The GitHub CLI (gh) isn't installed on this Mac"
        case .notSignedIn: "gh isn't signed in to GitHub"
        case .timeout: "GitHub didn't respond in time"
        case .rateLimited: "GitHub is limiting requests from this account"
        case .api: "GitHub returned an error"
        }
    }

    var advice: String {
        switch self {
        case .cliMissing: "Install it with brew install gh, sign in with gh auth login, then refresh."
        case .notSignedIn: "Run gh auth login in Terminal, then refresh."
        case .timeout: "Try again in a moment."
        case .rateLimited: "Wait a few minutes, then refresh."
        case .api(let message): message
        }
    }

    var shortReason: String {
        switch self {
        case .cliMissing: "gh isn't installed"
        case .notSignedIn: "gh isn't signed in"
        case .timeout: "GitHub didn't respond in time"
        case .rateLimited: "GitHub is limiting requests"
        case .api(let message): message
        }
    }

    static func singleLine(_ message: String) -> String {
        let text = message.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !text.isEmpty else { return "No further details." }
        return text.shortened(to: 240)
    }
}
