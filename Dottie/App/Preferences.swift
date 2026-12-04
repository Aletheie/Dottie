import Foundation

nonisolated enum RefreshInterval: Int, CaseIterable, Identifiable, Sendable {
    case off = 0
    case five = 5
    case fifteen = 15
    case thirty = 30
    case sixty = 60

    static let standard = RefreshInterval.fifteen

    var id: Int { rawValue }

    var title: String {
        self == .off ? "Off" : "Every \(rawValue) minutes"
    }

    var duration: Duration? {
        self == .off ? nil : .seconds(rawValue * 60)
    }
}

nonisolated struct Preferences {
    private enum Key {
        static let refreshMinutes = "refreshMinutes"
        static let notificationsEnabled = "notificationsEnabled"
        static let scope = "ownerScope"
        static let hidden = "hiddenItems"
        static let showsMaybe = "showsMaybe"
        static let priorityBranch = "priorityBranch"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var refreshInterval: RefreshInterval {
        get { (defaults.object(forKey: Key.refreshMinutes) as? Int).flatMap(RefreshInterval.init(rawValue:)) ?? .standard }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Key.refreshMinutes) }
    }

    var notificationsEnabled: Bool {
        get { defaults.object(forKey: Key.notificationsEnabled) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Key.notificationsEnabled) }
    }

    var showsMaybe: Bool {
        get { defaults.object(forKey: Key.showsMaybe) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Key.showsMaybe) }
    }

    /// An empty value is a choice (no branch is high-priority), so only a missing one falls back.
    var priorityBranch: String {
        get { defaults.string(forKey: Key.priorityBranch) ?? PriorityBranch.standard }
        nonmutating set { defaults.set(newValue, forKey: Key.priorityBranch) }
    }

    var scope: OwnerScope {
        get {
            guard let data = defaults.data(forKey: Key.scope) else { return .all }
            return (try? JSONDecoder().decode(OwnerScope.self, from: data)) ?? .all
        }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Key.scope) }
    }

    /// Item id to the `updatedAt` the item had when it was hidden.
    var hidden: [String: Date] {
        get {
            let stored = defaults.dictionary(forKey: Key.hidden) as? [String: Double] ?? [:]
            return stored.mapValues { Date(timeIntervalSince1970: $0) }
        }
        nonmutating set { defaults.set(newValue.mapValues(\.timeIntervalSince1970), forKey: Key.hidden) }
    }
}
