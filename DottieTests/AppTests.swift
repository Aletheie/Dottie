import Foundation
import Testing
@testable import Dottie

@Suite("Test runs")
struct TestRunTests {
    @Test func appStaysIdleWhileTestsRun() {
        let names = ProcessInfo.processInfo.environment.keys
            .filter { $0.localizedCaseInsensitiveContains("xc") || $0.localizedCaseInsensitiveContains("test") }
            .sorted()
        #expect(AppEnvironment.isRunningTests, "Variables seen: \(names)")
        #expect(AppEnvironment.isInert)
    }
}

@Suite("Notifications")
struct NotificationTests {
    @Test func nothingNewMeansNoMessage() {
        #expect(Notifier.message(for: []) == nil)
    }

    @Test func oneNewReviewRequest() throws {
        let review = try #require(Fixtures.board().item(withID: "A"))
        #expect(Notifier.message(for: [review]) == "New review request: \(review.title) (acme/app #20).")
    }

    @Test func mentionLeadsAndCountsTheRest() throws {
        let board = Fixtures.board()
        let mention = try #require(board.items(in: .mentions).first)
        let review = try #require(board.item(withID: "A"))
        let message = Notifier.message(for: [mention, review, review])
        #expect(message == "New mention: \(mention.title) (\(mention.reference)). And 2 more.")
    }
}

@Suite("Links")
struct LinkTests {
    @Test(arguments: [
        "https://github.com/acme/app/pull/1",
        "https://GitHub.com/acme/app/issues/2#issuecomment-3",
    ])
    func gitHubLinksOpen(_ link: String) throws {
        #expect(LinkOpener.isAllowed(try #require(URL(string: link))))
    }

    @Test(arguments: [
        "http://github.com/acme/app/pull/1",
        "https://github.com.example.org/acme/app",
        "https://example.org/github.com",
        "https://gist.github.com/someone/1",
        "file:///Applications/Calculator.app",
        "javascript:alert(1)",
        "x-apple.systempreferences:com.apple.preference.security",
    ])
    func everythingElseIsRefused(_ link: String) throws {
        #expect(!LinkOpener.isAllowed(try #require(URL(string: link))))
    }
}

@Suite("Saved settings")
struct PreferencesTests {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let name = "DottieTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test func startsWithTheDefaults() throws {
        try withDefaults { defaults in
            let preferences = Preferences(defaults: defaults)
            #expect(preferences.refreshInterval == .fifteen)
            #expect(preferences.notificationsEnabled)
            #expect(preferences.scope.isAll)
            #expect(preferences.hideStamps.isEmpty)
            #expect(preferences.twoApprovalIDs.isEmpty)
        }
    }

    @Test func remembersWhatWasChosen() throws {
        try withDefaults { defaults in
            let scope = OwnerScope(owners: [
                RepositoryOwner(login: "acme"),
                RepositoryOwner(login: "anna-test", isPersonal: true),
            ])
            let hideStamps = ["A": Fixtures.ago(days: 2), "T6:mention": Date.distantPast]

            let preferences = Preferences(defaults: defaults)
            preferences.refreshInterval = .off
            preferences.notificationsEnabled = false
            preferences.scope = scope
            preferences.hideStamps = hideStamps

            let reopened = Preferences(defaults: defaults)
            #expect(reopened.refreshInterval == .off)
            #expect(!reopened.notificationsEnabled)
            #expect(reopened.scope == scope)
            #expect(reopened.hideStamps == hideStamps)
        }
    }

    @Test func unknownIntervalFallsBackToTheDefault() throws {
        try withDefaults { defaults in
            defaults.set(7, forKey: "refreshMinutes")
            #expect(Preferences(defaults: defaults).refreshInterval == .fifteen)
        }
    }

    @Test func intervalsReadWell() {
        #expect(RefreshInterval.allCases.map(\.title) == [
            "Off", "Every 5 minutes", "Every 15 minutes", "Every 30 minutes", "Every 60 minutes",
        ])
        #expect(RefreshInterval.off.duration == nil)
        #expect(RefreshInterval.five.duration == .seconds(300))
    }
}

@Suite("Cache")
struct CacheTests {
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

    @Test func missingOrBrokenFileMeansNoCache() throws {
        try withCacheFile { file in
            #expect(BoardCache.load(from: file) == nil)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("not json".utf8).write(to: file)
            #expect(BoardCache.load(from: file) == nil)
        }
    }
}

@Suite("Status line")
struct StatusLineTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Prague")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func todayShowsTheTimeOnly() {
        #expect(AppModel.clockText(date(4, 9, 5), relativeTo: date(4, 18, 0), calendar: calendar) == "09:05")
        #expect(AppModel.clockText(date(4, 0, 0), relativeTo: date(4, 18, 0), calendar: calendar) == "00:00")
        #expect(AppModel.clockText(date(4, 17, 41), relativeTo: date(4, 18, 0), calendar: calendar) == "17:41")
    }

    @Test func anotherDayShowsTheDateToo() {
        #expect(AppModel.clockText(date(3, 17, 41), relativeTo: date(4, 8, 0), calendar: calendar) == "3 Dec, 17:41")
    }
}

@Suite("Window state")
@MainActor
struct WindowStateTests {
    private func makeModel() -> AppModel {
        AppModel.sample(board: Fixtures.boardData(), mentions: Fixtures.mentionsData(), now: Fixtures.now)
    }

    @Test func showsTheSameBoardAsTheBuilder() {
        let model = makeModel()
        #expect(model.board == Fixtures.board())
        #expect(model.selectedSection == .start)
        #expect(model.visibleItems.map(\.id) == Fixtures.board().picks.map(\.id))
        #expect(model.statusLine == "Updated \(AppModel.clockText(Fixtures.now, relativeTo: Fixtures.now))")
    }

    @Test func withoutDataThereIsNothingToShow() {
        let model = AppModel.sample(board: nil, error: .notSignedIn)
        #expect(!model.hasData)
        #expect(model.visibleItems.isEmpty)
        #expect(model.statusLine.isEmpty)
    }

    @Test func filterNarrowsTheListAndKeepsTheRanks() throws {
        let model = makeModel()
        let third = try #require(model.visiblePicks.dropFirst(2).first)
        model.filter = "  #\(third.pick.item.number) "
        #expect(model.isFiltering)
        #expect(model.visiblePicks.map(\.id) == [third.id])
        #expect(model.visiblePicks.first?.rank == 3)

        model.filter = "no such thing anywhere"
        #expect(model.visibleItems.isEmpty)
    }

    @Test func hidingMovesTheSelectionToTheNextRow() {
        let model = makeModel()
        let before = model.visibleItems
        let waiting = model.board.waitingCount
        model.selectedItemID = before[0].id

        model.hideSelectedItem()

        #expect(model.board.hiddenCount == 1)
        #expect(model.board.waitingCount == waiting - 1)
        #expect(!model.visibleItems.contains { $0.id == before[0].id })
        #expect(model.selectedItemID == before[1].id)

        model.unhideAll()
        #expect(model.board.hiddenCount == 0)
        #expect(model.board == Fixtures.board())
    }

    @Test func hidingTheLastRowSelectsTheOneAbove() throws {
        let model = makeModel()
        model.selectedSection = .assigned
        let rows = model.visibleItems
        try #require(rows.count >= 2)
        model.selectedItemID = rows[rows.count - 1].id
        model.hideSelectedItem()
        #expect(model.selectedItemID == rows[rows.count - 2].id)
    }

    @Test func changingTheListClearsTheSelectedRow() {
        let model = makeModel()
        model.selectedItemID = model.visibleItems.first?.id
        model.selectedSection = .needsAuthor
        #expect(model.selectedItemID == nil)
        #expect(model.visibleItems.map(\.id) == Fixtures.board().ids(in: .needsAuthor))
    }

    @Test func windowRequestsAreServedOnce() {
        let model = makeModel()
        #expect(!model.takeWindowRequest())
        model.showMainWindow(selecting: .mentions)
        #expect(model.selectedSection == .mentions)
        #expect(model.takeWindowRequest())
        #expect(!model.takeWindowRequest())
    }

    @Test func notificationWithAForeignLinkOpensDottieInstead() {
        let model = makeModel()
        model.openNotification(link: "https://example.org/acme/app/pull/1", section: SectionKind.reviewDirect.rawValue)
        #expect(model.selectedSection == .reviewDirect)
        #expect(model.takeWindowRequest())
    }

    @Test func anotherOrganizationFilterStartsFromAnEmptyBoard() {
        let model = makeModel()
        model.selectedItemID = "A"
        model.scope = OwnerScope(owners: [RepositoryOwner(login: "acme")])
        #expect(!model.hasData)
        #expect(model.board == .empty)
        #expect(model.selectedItemID == nil)
        #expect(model.statusLine == "Only acme")
    }
}
