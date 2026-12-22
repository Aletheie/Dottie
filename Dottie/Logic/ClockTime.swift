import Foundation

nonisolated enum ClockTime {
    static func text(for date: Date, relativeTo now: Date, calendar: Calendar = .current) -> String {
        let time = date.formatted(Date.VerbatimFormatStyle(
            format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            timeZone: calendar.timeZone,
            calendar: calendar
        ))
        if calendar.isDate(date, inSameDayAs: now) { return time }
        let day = date.formatted(Date.VerbatimFormatStyle(
            format: "\(day: .defaultDigits) \(month: .abbreviated)",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: calendar.timeZone,
            calendar: calendar
        ))
        return "\(day), \(time)"
    }
}
