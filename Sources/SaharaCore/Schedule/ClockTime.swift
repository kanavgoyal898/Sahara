import Foundation

/// A time of day, to the minute.
public struct ClockTime: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let hour: Int
    public let minute: Int

    public init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// For values already known to be in range.
    private init(validHour hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    /// Parses `8:30`, `08:30`, `20:15`, `8:30am`, `8pm` or `12:05 AM`.
    /// A bare hour needs am/pm, so `8` alone is rejected as ambiguous.
    public static func parse(_ text: String) -> ClockTime? {
        var body = text.trimmingCharacters(in: .whitespaces).lowercased()
        var meridiem: String?
        for suffix in ["am", "pm"] where body.hasSuffix(suffix) {
            meridiem = suffix
            body = String(body.dropLast(2)).trimmingCharacters(in: .whitespaces)
        }
        let parts = body.split(separator: ":", omittingEmptySubsequences: false)
        let allDigits = parts.allSatisfy { !$0.isEmpty && $0.count <= 2 && $0.allSatisfy { ("0"..."9").contains($0) } }
        guard (1...2).contains(parts.count), allDigits, var hour = Int(parts[0]) else { return nil }
        if parts.count == 2 && parts[1].count != 2 { return nil }
        if parts.count == 1 && meridiem == nil { return nil }
        let minute = parts.count == 2 ? Int(parts[1]) ?? 0 : 0
        if let meridiem {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (meridiem == "pm" ? 12 : 0)
        }
        return ClockTime(hour: hour, minute: minute)
    }

    public var minutesSinceMidnight: Int { hour * 60 + minute }

    /// The time `minutes` later (or earlier, if negative), and how many days
    /// that crossed: -1 for the day before, +1 for the day after.
    public func adding(minutes: Int) -> (time: ClockTime, dayOffset: Int) {
        let total = minutesSinceMidnight + minutes
        let day = 24 * 60
        let offset = Int((Double(total) / Double(day)).rounded(.down))
        let wrapped = total - offset * day
        return (ClockTime(validHour: wrapped / 60, minute: wrapped % 60), offset)
    }

    /// 24-hour `HH:MM`.
    public var description: String { String(format: "%02d:%02d", hour, minute) }

    public static func < (lhs: ClockTime, rhs: ClockTime) -> Bool {
        lhs.minutesSinceMidnight < rhs.minutesSinceMidnight
    }
}
