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

    @Test func offNeverRefreshesAndTheRestCountInMinutes() {
        #expect(RefreshInterval.off.duration == nil)
        #expect(RefreshInterval.five.duration == .seconds(300))
    }
}
