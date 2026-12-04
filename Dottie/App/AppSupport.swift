import AppKit
import ServiceManagement

nonisolated enum AppEnvironment {
    static let isRunningTests: Bool = {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil
    }()

    static let isPreview: Bool = {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" || environment["XCODE_RUNNING_FOR_PLAYGROUNDS"] == "1"
    }()

    /// Tests and previews must never reach GitHub, the user's settings, the cache or notifications.
    static var isInert: Bool { isRunningTests || isPreview }
}

/// Links come from API data, so only the ones that lead to github.com over https are ever opened.
nonisolated enum LinkOpener {
    static func isAllowed(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host()?.lowercased() == "github.com"
    }

    @MainActor
    static func open(_ url: URL?) {
        guard let url, isAllowed(url) else { return }
        NSWorkspace.shared.open(url)
    }
}

enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    /// Only meaningful while the app is finishing its launch: it reads the Apple event that started it.
    static var wasLaunchedAtLogin: Bool {
        #if DEBUG
        // Lets a debug build rehearse the quiet start without logging out.
        if UserDefaults.standard.bool(forKey: "SimulateLoginLaunch") { return true }
        #endif
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == kAEOpenApplication else {
            return false
        }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
