import Foundation

nonisolated enum PrivateFile {
    static func url(named name: String, in directory: URL) -> URL {
        let folder = Bundle.main.bundleIdentifier ?? "Dottie"
        return directory
            .appending(path: folder, directoryHint: .isDirectory)
            .appending(path: name, directoryHint: .notDirectory)
    }

    /// Nobody but the user may read the folder or the file.
    static func write(_ data: Data, to url: URL) throws {
        let files = FileManager.default
        try files.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try data.write(to: url, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
