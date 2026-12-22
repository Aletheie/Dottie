import Foundation

/// The user's notes are theirs to keep, so they live in Application Support and not with the cache.
nonisolated enum NotesFile {
    private static var fileURL: URL { PrivateFile.url(named: "notes.json", in: .applicationSupportDirectory) }

    static func load(from url: URL = fileURL) -> [Note] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Note].self, from: data)) ?? []
    }

    @discardableResult
    static func save(_ notes: [Note], to url: URL = fileURL) -> Bool {
        do {
            try PrivateFile.write(JSONEncoder().encode(notes), to: url)
            return true
        } catch {
            return false
        }
    }
}
