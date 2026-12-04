import Foundation

nonisolated enum Age {
    static let day: TimeInterval = 86_400

    static func text(from start: Date, to now: Date) -> String {
        text(seconds: now.timeIntervalSince(start))
    }

    static func text(seconds: TimeInterval) -> String {
        let parts = parts(seconds: seconds)
        return "\(parts.value) \(parts.unit)"
    }

    static func parts(seconds: TimeInterval) -> (value: Int, unit: String) {
        let minutes = Int((max(seconds, 0) / 60).rounded())
        if minutes < 60 { return (max(minutes, 1), "min") }
        let hours = Int((Double(minutes) / 60).rounded())
        if hours < 48 { return (hours, "h") }
        let days = Int((Double(hours) / 24).rounded())
        if days < 14 { return (days, "d") }
        if days < 60 { return (Int((Double(days) / 7).rounded()), "wk") }
        return (Int((Double(days) / 30).rounded()), "mo")
    }

    static func pips(from start: Date, to now: Date) -> Int {
        let hours = max(now.timeIntervalSince(start), 0) / 3_600
        switch hours {
        case ..<1: return 1
        case ..<4: return 2
        case ..<24: return 3
        case ..<72: return 4
        case ..<168: return 5
        default: return 6
        }
    }

    static func days(from start: Date, to now: Date) -> Double {
        max(now.timeIntervalSince(start), 0) / day
    }
}
