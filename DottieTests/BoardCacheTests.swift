import Foundation
import Testing
@testable import Dottie

@Suite("Cache")
struct BoardCacheTests {
    private func withCacheFile(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "DottieTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder.appending(path: "board.json", directoryHint: .notDirectory))
    }

    @Test func boardSurvivesARoundTripAndStaysPrivate() throws {
        try withCacheFile { file in
            let mentions = MentionFinder.result(in: Fixtures.mentionsData(), me: Fixtures.me)
            let scope = OwnerScope(owners: [RepositoryOwner(login: "acme")])
            BoardCache.save(
                CachedBoard(
                    savedAt: Fixtures.now,
                    scope: scope,
                    board: Fixtures.boardData(),
                    mentions: mentions,
                    releases: [],
                    priorityBranch: PriorityBranch.defaultPrefix
                ),
                to: file
            )

            let loaded = try #require(BoardCache.load(from: file))
            #expect(loaded.savedAt == Fixtures.now)
            #expect(loaded.scope == scope)
            #expect(loaded.mentions == mentions)
            let rebuilt = BoardBuilder.build(board: loaded.board, mentions: loaded.mentions, now: Fixtures.now)
            #expect(rebuilt == Fixtures.board())

            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(!text.contains("\"body\""))
        }
    }

    @Test func releasesGoWithThePrefixTheyWereFoundFor() {
        var cache = CachedBoard(
            savedAt: Fixtures.now,
            scope: .all,
            board: Fixtures.boardData(),
            mentions: MentionsResult(),
            releases: [Fixtures.release("R", number: 90, commitAuthors: [Fixtures.me])],
            priorityBranch: "release/"
        )
        cache.setPriorityBranch("release/")
        #expect(cache.releases.map(\.id) == ["R"])

        cache.setPriorityBranch("hotfix/")
        #expect(cache.releases.isEmpty)
        #expect(cache.priorityBranch == "hotfix/")
    }

    @Test func missingOrBrokenFileMeansNoCache() throws {
        try withCacheFile { file in
            #expect(BoardCache.load(from: file) == nil)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("not json".utf8).write(to: file)
            #expect(BoardCache.load(from: file) == nil)
        }
    }
}
