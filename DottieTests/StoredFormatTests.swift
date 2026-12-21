import Foundation
import Testing
@testable import Dottie

/// Literal data as earlier versions of the app wrote it. A rename in the code must not change it.
@Suite("Stored formats")
struct StoredFormatTests {
    private let notes = #"""
    [
        {
            "id": "0B5E1C5A-6E0B-4B58-9A3C-6B0E8F1D2A47",
            "text": "Ask sam about acme\/app#12",
            "createdAt": 821692800
        },
        {
            "id": "7D3F9A10-2C44-4E7B-8F55-1A9C0D6E3B82",
            "text": "Reply to lena",
            "createdAt": 821692800,
            "doneAt": 821696400.5
        }
    ]
    """#

    private let ownerScope = #"""
    {
        "owners": [
            { "login": "acme", "isPersonal": false, "name": "Acme" },
            { "login": "noor", "isPersonal": true }
        ]
    }
    """#

    private let pins = #"""
    [
        {
            "id": "PR_5",
            "kind": "waiting",
            "title": "Cards",
            "url": "https:\/\/github.com\/acme\/app\/pull\/5",
            "repo": "acme\/app",
            "number": 5,
            "author": "noor",
            "since": 821692800,
            "updatedAt": 821692860
        },
        {
            "id": "PR_6",
            "kind": "fix",
            "title": "Checkout",
            "repo": "acme\/app",
            "number": 6,
            "author": "ivo",
            "since": 821692800
        }
    ]
    """#

    private var settings: [String: Any] {
        [
            "refreshMinutes": 30,
            "notificationsEnabled": false,
            "ownerScope": Data(ownerScope.utf8),
            "hiddenItems": ["PR_3": 1_800_000_000.0, "PR_4:mention": -62_135_769_600.0],
            "showsMaybe": false,
            "priorityBranch": "hotfix/",
            "twoApprovals": ["PR_1", "PR_2"],
            "pins": Data(pins.utf8),
            "showsNotes": true,
            "notesRepository": "acme/app",
        ]
    }

    private func withDefaults(_ body: (UserDefaults, _ suite: String) throws -> Void) throws {
        let suite = "DottieTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults, suite)
    }

    private func json(_ data: Data) throws -> NSObject {
        try #require(try JSONSerialization.jsonObject(with: data) as? NSObject)
    }

    /// The order of JSON keys varies, so stored JSON is compared parsed.
    private func comparable(_ settings: [String: Any]) throws -> NSDictionary {
        try settings.mapValues { value in
            if let data = value as? Data { try json(data) } else { value }
        } as NSDictionary
    }

    @Test func notesFileIsReadAndWrittenAsBefore() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "DottieTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "notes.json", directoryHint: .notDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(notes.utf8).write(to: file)

        let loaded = NotesFile.load(from: file)
        #expect(loaded == [
            Note(
                id: try #require(UUID(uuidString: "0B5E1C5A-6E0B-4B58-9A3C-6B0E8F1D2A47")),
                text: "Ask sam about acme/app#12",
                createdAt: Fixtures.now
            ),
            Note(
                id: try #require(UUID(uuidString: "7D3F9A10-2C44-4E7B-8F55-1A9C0D6E3B82")),
                text: "Reply to lena",
                createdAt: Fixtures.now,
                doneAt: Fixtures.now.addingTimeInterval(3_600.5)
            ),
        ])

        #expect(NotesFile.save(loaded, to: file))
        #expect(try json(Data(contentsOf: file)) == json(Data(notes.utf8)))
    }

    @Test func storedSettingsAreRead() throws {
        try withDefaults { defaults, suite in
            defaults.setPersistentDomain(settings, forName: suite)
            let preferences = Preferences(defaults: defaults)

            #expect(preferences.refreshInterval == .thirty)
            #expect(!preferences.notificationsEnabled)
            #expect(preferences.scope == OwnerScope(owners: [
                RepositoryOwner(login: "acme", name: "Acme"),
                RepositoryOwner(login: "noor", isPersonal: true),
            ]))
            #expect(preferences.hideStamps == ["PR_3": Fixtures.now, "PR_4:mention": .distantPast])
            #expect(!preferences.showsMaybe)
            #expect(preferences.priorityBranchPrefix == "hotfix/")
            #expect(preferences.twoApprovalIDs == ["PR_1", "PR_2"])
            #expect(preferences.showsNotes)
            #expect(preferences.notesRepository == "acme/app")

            let pins = preferences.pins
            #expect(pins.map(\.kind) == [.withReviewers, .needsAuthor])
            #expect(pins.map(\.id) == ["PR_5", "PR_6"])
            #expect(pins.map(\.title) == ["Cards", "Checkout"])
            #expect(pins.map(\.url) == [URL(string: "https://github.com/acme/app/pull/5"), nil])
            #expect(pins.map(\.repo) == ["acme/app", "acme/app"])
            #expect(pins.map(\.number) == [5, 6])
            #expect(pins.map(\.author) == ["noor", "ivo"])
            #expect(pins.map(\.since) == [Fixtures.now, Fixtures.now])
            #expect(pins.map(\.updatedAt) == [Fixtures.now.addingTimeInterval(60), nil])
        }
    }

    @Test func settingsAreWrittenAsBefore() throws {
        try withDefaults { source, sourceSuite in
            source.setPersistentDomain(settings, forName: sourceSuite)
            let stored = Preferences(defaults: source)

            try withDefaults { defaults, suite in
                let preferences = Preferences(defaults: defaults)
                preferences.refreshInterval = stored.refreshInterval
                preferences.notificationsEnabled = stored.notificationsEnabled
                preferences.scope = stored.scope
                preferences.hideStamps = stored.hideStamps
                preferences.showsMaybe = stored.showsMaybe
                preferences.priorityBranchPrefix = stored.priorityBranchPrefix
                preferences.twoApprovalIDs = stored.twoApprovalIDs
                preferences.pins = stored.pins
                preferences.showsNotes = stored.showsNotes
                preferences.notesRepository = stored.notesRepository

                let written = try #require(defaults.persistentDomain(forName: suite))
                #expect(try comparable(written) == comparable(settings))
            }
        }
    }

    @Test func storedRawValuesStayTheSame() {
        #expect(SectionKind.allCases.map(\.rawValue) == [
            "start", "reviewDirect", "mentions", "ready", "fix", "reviewTeam",
            "maybe", "waiting", "drafts", "assigned", "created",
        ])
        #expect(RefreshInterval.allCases.map(\.rawValue) == [0, 5, 15, 30, 60])
    }

    /// A delivered notification can wait in Notification Center while the app is updated.
    @Test @MainActor func deliveredNotificationStillOpensItsList() {
        #expect(Notifier.urlKey == "url")
        #expect(Notifier.sectionKey == "section")

        let model = AppModel.sample(board: Fixtures.boardData(), now: Fixtures.now)
        model.openNotification(link: nil, section: "waiting")
        #expect(model.selectedSection == .withReviewers)
        model.openNotification(link: nil, section: "fix")
        #expect(model.selectedSection == .needsAuthor)
    }
}
