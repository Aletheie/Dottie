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
