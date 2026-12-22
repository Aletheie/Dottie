import Foundation

actor TokenSource {
    private var executable: URL?
    private var token: String?
    private var lookup: Task<Result<String, GitHubError>, Never>?

    func current() async throws(GitHubError) -> String {
        if let token { return token }
        return try await fetch()
    }

    /// Another caller may have replaced the refused token already; then the new one is used.
    func refresh(replacing refused: String) async throws(GitHubError) -> String {
        if token == refused { token = nil }
        return try await current()
    }

    /// A refresh sends several requests at once, and the actor lets each of them in while the CLI runs,
    /// so they share one lookup.
    private func fetch() async throws(GitHubError) -> String {
        if let lookup { return try await lookup.value.get() }
        let task = Task { await ask() }
        lookup = task
        let result = await task.value
        lookup = nil
        if case .success(let fresh) = result { token = fresh }
        return try result.get()
    }

    private func ask() async -> Result<String, GitHubError> {
        if executable == nil {
            executable = await GitHubCLI.locate()
        }
        guard let executable else { return .failure(.cliMissing) }
        do throws(GitHubError) {
            return .success(try await GitHubCLI.token(using: executable))
        } catch {
            // The CLI moved or was removed since it was found; look again next time.
            if error == .cliMissing { self.executable = nil }
            return .failure(error)
        }
    }
}
