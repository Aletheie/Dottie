import Foundation

nonisolated enum BoardCache {
    private static var fileURL: URL { PrivateFile.url(named: "board.json", in: .cachesDirectory) }

    static func load(from url: URL = fileURL) -> CachedBoard? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? GitHubJSON.makeDecoder().decode(CachedBoard.self, from: data)
    }

    static func save(_ cache: CachedBoard, to url: URL = fileURL) {
        do {
            try PrivateFile.write(GitHubJSON.makeEncoder().encode(cache), to: url)
        } catch {
            // The cache is a convenience; without it the app just starts empty.
        }
    }
}
