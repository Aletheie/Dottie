import AppKit
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppEnvironment.isInert else { return }
        let model = AppModel.shared
        UNUserNotificationCenter.current().delegate = self

        // The system never opens the window at launch. Dottie opens it itself, unless it was
        // started as a login item: then it waits quietly in the Dock and the menu bar.
        if !LoginItem.wasLaunchedAtLogin {
            model.showMainWindow()
        }
        model.start()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        AppModel.shared.appDidBecomeActive()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // A minimized window is brought back by the system.
        if hasVisibleWindows || sender.windows.contains(where: \.isMiniaturized) {
            return true
        }
        AppModel.shared.showMainWindow()
        return false
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let details = response.notification.request.content.userInfo
        let link = details[Notifier.urlKey] as? String
        let section = details[Notifier.sectionKey] as? String
        Task { @MainActor in
            AppModel.shared.openNotification(link: link, section: section)
        }
        completionHandler()
    }
}
