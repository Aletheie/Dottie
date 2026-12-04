import Foundation
import UserNotifications

nonisolated enum Notifier {
    static let urlKey = "url"
    static let sectionKey = "section"

    static func message(for items: [BoardItem]) -> String? {
        guard let first = items.first else { return nil }
        let lead = if first.kind == .mentions {
            "New mention"
        } else if first.carriesMyChanges {
            "A release with your changes"
        } else {
            "New review request"
        }
        var text = "\(lead): \(first.title) (\(first.reference))."
        if items.count > 1 {
            text += " And \(items.count - 1) more."
        }
        return text
    }

    /// The system asks the user only the first time; later calls change nothing.
    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
    }

    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    static func post(for items: [BoardItem]) async {
        guard let first = items.first, let body = message(for: items) else { return }
        let content = UNMutableNotificationContent()
        content.body = body
        // One new item opens on GitHub; several open Dottie on the right list.
        if items.count == 1, let url = first.url {
            content.userInfo[urlKey] = url.absoluteString
        }
        content.userInfo[sectionKey] = first.kind.rawValue
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
