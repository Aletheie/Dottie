import Foundation

/// The token comes from the GitHub CLI, so Dottie needs no login flow of its own. It is handed to
/// the caller and nothing else: never written to disk, never logged, and the CLI's error output
/// is discarded unread.
nonisolated enum GitHubCLI {
    static let host = "github.com"

    private struct Output {
        var status: Int32
        var text: String
        var wasStopped: Bool
    }

    static func candidatePaths(home: String = FileManager.default.homeDirectoryForCurrentUser.path) -> [String] {
        ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", home + "/.local/bin/gh"]
    }

    static let inheritedVariables = [
        "HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "LC_ALL", "LC_CTYPE", "__CF_USER_TEXT_ENCODING",
        "GH_CONFIG_DIR", "XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_DATA_HOME",
    ]

    /// Built from an allow-list. Token overrides such as `GITHUB_TOKEN` are left out, so Dottie
    /// always uses the account stored by `gh auth login`, however the app was launched. So is
    /// anything a debugger or another tool injected, such as `DYLD_INSERT_LIBRARIES`.
    static func environment(from base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var environment = base.filter { inheritedVariables.contains($0.key) }
        environment["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
        environment["GH_PROMPT_DISABLED"] = "1"
        environment["GH_NO_UPDATE_NOTIFIER"] = "1"
        environment["NO_COLOR"] = "1"
        return environment
    }

    /// A GUI app doesn't inherit the shell's PATH, so look in the usual places first
    /// and ask a login shell only as a last resort.
    @concurrent
    static func locate() async -> URL? {
        let files = FileManager.default
        for path in candidatePaths() where files.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        guard
            let output = try? run(URL(fileURLWithPath: "/bin/zsh"), ["-lc", "command -v gh"]),
            output.status == 0,
            let line = output.text.split(whereSeparator: \.isNewline).last.map(String.init),
            line.hasPrefix("/"),
            files.isExecutableFile(atPath: line)
        else {
            return nil
        }
        return URL(fileURLWithPath: line)
    }

    @concurrent
    static func token(using executable: URL) async throws(GitHubError) -> String {
        guard let output = try? run(executable, ["auth", "token", "--hostname", host]) else {
            throw .cliMissing
        }
        // A CLI that hung, on a keychain prompt for one, isn't a CLI that is signed out.
        if output.wasStopped { throw .timeout }
        let token = output.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard output.status == 0, isPlausibleToken(token) else {
            throw .notSignedIn
        }
        return token
    }

    /// A token goes into a request header, so it must be one line of plain printable characters.
    static func isPlausibleToken(_ token: String) -> Bool {
        !token.isEmpty && token.count < 1_024 && token.unicodeScalars.allSatisfy { $0.isASCII && $0.value > 0x20 && $0.value < 0x7F }
    }

    private static func run(_ executable: URL, _ arguments: [String]) throws -> Output {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()

        // A stuck CLI is stopped after 15 seconds, so it can't stall a refresh for good.
        let processID = process.processIdentifier
        let watchdog = DispatchWorkItem { kill(processID, SIGTERM) }
        DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(15), execute: watchdog)
        defer { watchdog.cancel() }

        let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
        process.waitUntilExit()
        return Output(
            status: process.terminationStatus,
            text: String(decoding: data, as: UTF8.self),
            wasStopped: process.terminationReason == .uncaughtSignal
        )
    }
}

/// The only place the token lives: in memory, for the life of the app.
actor TokenSource {
    private var executable: URL?
    private var token: String?
    private var lookup: Task<Result<String, GitHubError>, Never>?

    func current() async throws(GitHubError) -> String {
        if let token { return token }
        return try await fetched()
    }

    /// For a caller whose token GitHub refused. If another caller replaced it meanwhile, the new one is used.
    func refreshed(replacing refused: String) async throws(GitHubError) -> String {
        if token == refused { token = nil }
        return try await current()
    }

    /// A refresh sends several requests at once; the actor lets each of them in while the CLI runs,
    /// so they share the lookup that is already under way.
    private func fetched() async throws(GitHubError) -> String {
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
