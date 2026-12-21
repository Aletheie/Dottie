import Foundation
import Testing
@testable import Dottie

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
