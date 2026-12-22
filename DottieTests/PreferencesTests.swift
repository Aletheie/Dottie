import Foundation
import Testing
@testable import Dottie

struct PreferencesTests {
    @Test func missingSettingsStartFromTheirDefaults() throws {
        try Fixtures.withDefaults { defaults, _ in
            let preferences = Preferences(defaults: defaults)
            #expect(preferences.refreshInterval == .fifteen)
            #expect(preferences.notificationsEnabled)
            #expect(preferences.showsMaybe)
            #expect(preferences.priorityBranchPrefix == "release/")
        }
    }

    @Test func anEmptyPriorityBranchIsRemembered() throws {
        try Fixtures.withDefaults { defaults, _ in
            Preferences(defaults: defaults).priorityBranchPrefix = ""
            #expect(Preferences(defaults: defaults).priorityBranchPrefix == "")
        }
    }

    @Test func unknownIntervalFallsBackToTheDefault() throws {
        try Fixtures.withDefaults { defaults, _ in
            defaults.set(7, forKey: "refreshMinutes")
            #expect(Preferences(defaults: defaults).refreshInterval == .fifteen)
        }
    }

    @Test(arguments: [
        [:],
        ["pins": Data(
            #"[ {"id":"A","kind":"ready","title":"T","repo":"acme/app","number":1,"author":"sam","since":0} ]"#.utf8
        )],
        ["pins": Data("not pins".utf8)],
    ])
    @MainActor
    func launchLeavesSavedSettingsAlone(saved: [String: Data]) throws {
        try Fixtures.withDefaults { defaults, suite in
            defaults.setPersistentDomain(saved, forName: suite)

            _ = AppModel(preferences: Preferences(defaults: defaults))

            let left = defaults.persistentDomain(forName: suite) ?? [:]
            #expect(left as NSDictionary == saved as NSDictionary)
        }
    }

    @Test func offNeverRefreshesAndTheRestCountInMinutes() {
        #expect(RefreshInterval.off.duration == nil)
        #expect(RefreshInterval.five.duration == .seconds(300))
    }
}
