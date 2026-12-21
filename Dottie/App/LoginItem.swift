import Foundation
import ServiceManagement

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
