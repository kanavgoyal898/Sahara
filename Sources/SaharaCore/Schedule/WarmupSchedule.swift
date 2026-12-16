import Foundation

/// A warm-up that runs at the same time on chosen days.
public struct WarmupSchedule: Equatable, Sendable {
    /// Every schedule's launchd label starts with this, so Sahara only ever
    /// lists or removes its own jobs.
    public static let labelPrefix = "com.github.kanavgoyal898.sahara.warmup."

    public let start: ClockTime
    public let days: ScheduleDays
    public let mode: HeatMode
    /// Used when `target` is `nil`.
    public let preset: Preset
    /// A custom target, already clamped to the mode's safe range.
    public let target: Double?
    public let duration: Double

    public init(
        start: ClockTime, days: ScheduleDays = .daily, mode: HeatMode = .chassis, preset: Preset = .cozy,
        target: Double? = nil, duration: Double? = nil
    ) {
        self.start = start
        self.days = days
        self.mode = mode
        self.preset = preset
        self.target = target.map { SafetyLimits.clampTarget($0, for: mode).target }
        self.duration = duration ?? mode.defaultDuration
    }

    /// A schedule that starts early enough for the Mac to be warm by `readyBy`.
    /// Days move back too when the start falls before midnight.
    public static func ready(
        by readyBy: ClockTime, days: ScheduleDays = .daily, mode: HeatMode = .chassis, preset: Preset = .cozy,
        target: Double? = nil, duration: Double? = nil
    ) -> WarmupSchedule {
        let (start, offset) = readyBy.adding(minutes: -Int(mode.warmUpLead / 60))
        return WarmupSchedule(
            start: start, days: days.shifted(by: offset), mode: mode, preset: preset, target: target,
            duration: duration)
    }

    /// When the Mac should be warm.
    public var readyAt: ClockTime { start.adding(minutes: Int(mode.warmUpLead / 60)).time }

    /// `false` if the session ends before the Mac has had time to get warm.
    public var lastsUntilReady: Bool { duration >= mode.warmUpLead }

    public var targetCelsius: Double { target ?? preset.target(for: mode) }

    /// Unique per start time and days, so adding the same slot again replaces it.
    public var label: String {
        Self.labelPrefix + String(format: "%02d%02d", start.hour, start.minute) + "." + days.slug
    }

    /// Minutes either side of its start time that a job may still run.
    static let startTolerance = 10

    /// The start time of the job called `label`, if `now` is too far from it.
    ///
    /// launchd runs a job it missed while the Mac slept as soon as the Mac
    /// wakes, which can be hours later. `nil` for anything but Sahara's jobs.
    public static func missedStart(label: String?, now: ClockTime) -> ClockTime? {
        guard let label, label.hasPrefix(labelPrefix) else { return nil }
        // The label holds the time as HHMM; see `label`.
        let digits = label.dropFirst(labelPrefix.count).prefix(4)
        guard digits.count == 4, let hour = Int(digits.prefix(2)), let minute = Int(digits.suffix(2)),
            let start = ClockTime(hour: hour, minute: minute)
        else { return nil }
        let apart = abs(now.minutesSinceMidnight - start.minutesSinceMidnight)
        return min(apart, 24 * 60 - apart) > startTolerance ? start : nil
    }

    /// Arguments for `sahara` that run this warm-up unattended.
    public var arguments: [String] {
        // What to steer by is chosen at run time, so it isn't stored.
        var arguments = ["start", "--no-interactive"]
        if let target {
            arguments += ["--target", String(format: "%g", target)]
        } else {
            arguments += ["--preset", preset.rawValue]
        }
        let seconds = Int(duration.rounded())
        arguments += ["--duration", seconds % 60 == 0 ? "\(seconds / 60)m" : "\(seconds)s"]
        return arguments
    }

    /// Rebuilds a schedule from `arguments`, as stored in a launchd job.
    public init?(arguments: [String], start: ClockTime, days: ScheduleDays, mode: HeatMode = .chassis) {
        guard arguments.first == "start" else { return nil }
        func value(_ flag: String) -> String? {
            arguments.firstIndex(of: flag).flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
        }
        // v0.4.0 stored --mode; it's ignored here and dropped on migration.
        let preset = value("--preset").flatMap(Preset.init(rawValue:)) ?? .cozy
        let target = value("--target").flatMap(Double.init)
        let duration = value("--duration").flatMap { try? SessionDuration.parse($0) }
        self.init(start: start, days: days, mode: mode, preset: preset, target: target, duration: duration)
    }
}
