import Foundation

/// The user's notes are theirs to keep, so they live in Application Support and not with the cache.
nonisolated enum NotesFile {
    static var fileURL: URL {
        let folder = Bundle.main.bundleIdentifier ?? "Dottie"
        return URL.applicationSupportDirectory
            .appending(path: folder, directoryHint: .isDirectory)
            .appending(path: "notes.json", directoryHint: .notDirectory)
    }

    static func load(from url: URL = fileURL) -> [NoteTask] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([NoteTask].self, from: data)) ?? []
    }

    @discardableResult
    static func save(_ tasks: [NoteTask], to url: URL = fileURL) -> Bool {
        let files = FileManager.default
        do {
            try files.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try JSONEncoder().encode(tasks).write(to: url, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch {
            return false
        }
    }
}
