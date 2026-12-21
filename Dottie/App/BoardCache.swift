import Foundation

/// The last board, kept on disk to show something right after launch. It holds what the rows show,
/// which for a mention is a short excerpt. Whole comments and the token are never part of it.
nonisolated struct CachedBoard: Codable, Sendable {
    var savedAt: Date
    var scope: OwnerScope
    var board: BoardData
    var mentions: MentionsResult
    var followUps: FollowUpsData?
    var releases: [PullRequestNode]
    /// The prefix the releases were found for; under another one they'd be the wrong branches.
    var priorityBranch: String
}

nonisolated enum BoardCache {
    static var fileURL: URL {
        let folder = Bundle.main.bundleIdentifier ?? "Dottie"
        return URL.cachesDirectory
            .appending(path: folder, directoryHint: .isDirectory)
            .appending(path: "board.json", directoryHint: .notDirectory)
    }

    static func load(from url: URL = fileURL) -> CachedBoard? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? GitHubJSON.makeDecoder().decode(CachedBoard.self, from: data)
    }

    static func save(_ cache: CachedBoard, to url: URL = fileURL) {
        let files = FileManager.default
        do {
            try files.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            let data = try GitHubJSON.makeEncoder().encode(cache)
            try data.write(to: url, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            // The cache is a convenience; without it the app just starts empty.
        }
    }
}
