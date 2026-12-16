import Foundation

/// Converts schedules to and from launchd job definitions (property lists).
public enum LaunchAgent {
    public static func propertyList(
        for schedule: WarmupSchedule, executable: String, logFile: String
    ) -> [String: Any] {
        let time = ["Hour": schedule.start.hour, "Minute": schedule.start.minute]
        let intervals: [[String: Int]] =
            schedule.days.isDaily
            ? [time]
            : schedule.days.sorted.map { time.merging(["Weekday": $0]) { _, new in new } }
        return [
            "Label": schedule.label,
            "ProgramArguments": [executable] + schedule.arguments,
            "StartCalendarInterval": intervals,
            "StandardOutPath": logFile,
            "StandardErrorPath": logFile,
            "RunAtLoad": false,
        ]
    }

    public static func encode(_ propertyList: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: propertyList, format: .xml, options: 0)
    }

    /// The schedule a job file describes, or `nil` if it isn't one of Sahara's.
    public static func decode(_ data: Data, mode: HeatMode = .chassis) -> WarmupSchedule? {
        guard
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let label = plist["Label"] as? String, label.hasPrefix(WarmupSchedule.labelPrefix),
            let arguments = plist["ProgramArguments"] as? [String], !arguments.isEmpty,
            let intervals = plist["StartCalendarInterval"] as? [[String: Int]],
            let hour = intervals.first?["Hour"], let minute = intervals.first?["Minute"],
            let start = ClockTime(hour: hour, minute: minute)
        else { return nil }
        // launchd accepts 0 or 7 for Sunday.
        let weekdays = Set(intervals.compactMap { $0["Weekday"] }.map { $0 == 0 ? 7 : $0 })
        let days = weekdays.isEmpty ? .daily : (ScheduleDays(weekdays) ?? .daily)
        return WarmupSchedule(arguments: Array(arguments.dropFirst()), start: start, days: days, mode: mode)
    }

    /// `true` if a job file passes options that `sahara start` no longer accepts.
    public static func hasLegacyArguments(_ data: Data) -> Bool {
        let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        let arguments = (plist?["ProgramArguments"] as? [String]) ?? []
        return arguments.contains("--mode") || arguments.contains("-m")
    }

    /// The program a job file runs, for spotting schedules that point at a moved binary.
    public static func executable(in data: Data) -> String? {
        let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return (plist?["ProgramArguments"] as? [String])?.first
    }
}
