import Testing
@testable import Dottie

struct AppEnvironmentTests {
    @Test func appStaysIdleWhileTestsRun() {
        #expect(AppEnvironment.isInert)
    }
}
