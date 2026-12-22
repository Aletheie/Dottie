import Foundation
import Testing
@testable import Dottie

struct BoardCacheTests {
    @Test func boardSurvivesARoundTripAndStaysPrivate() throws {
        try Fixtures.withTemporaryFile { file in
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
            #expect(rebuilt == Fixtures.fullBoard())

            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(!text.contains("\"body\""))
        }
    }

    @Test func releasesGoOnlyWhenThePrefixChanges() {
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
    }

    @Test func missingOrBrokenFileMeansNoCache() throws {
        try Fixtures.withTemporaryFile { file in
            #expect(BoardCache.load(from: file) == nil)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data("not json".utf8).write(to: file)
            #expect(BoardCache.load(from: file) == nil)
        }
    }
}
