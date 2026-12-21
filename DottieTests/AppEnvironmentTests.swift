import Foundation
import Testing
@testable import Dottie

@Suite("Test runs")
struct AppEnvironmentTests {
    @Test func appStaysIdleWhileTestsRun() {
        let names = ProcessInfo.processInfo.environment.keys
            .filter { $0.localizedCaseInsensitiveContains("xc") || $0.localizedCaseInsensitiveContains("test") }
            .sorted()
        #expect(AppEnvironment.isRunningTests, "Variables seen: \(names)")
        #expect(AppEnvironment.isInert)
    }
}
