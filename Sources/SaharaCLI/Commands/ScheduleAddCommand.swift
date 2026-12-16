import ArgumentParser
import Foundation
import SaharaCore

struct ScheduleAddCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "add",
        abstract: "Schedule a warm-up.",
        discussion: """
            Give the time to start, or use --ready-by for when the Mac should already be
            warm: Sahara then starts 30 minutes earlier.
            Adding the same start time and days again replaces that schedule.

            Examples:
              sahara schedule add 8:30
              sahara schedule add --ready-by 9:00 --days weekdays
              sahara schedule add 7pm --days mon,wed,fri --preset warm --duration 1h
            """
    )

    @Argument(help: "When to start, e.g. 8:30, 20:15 or 7pm.")
    var time: String?

    @Option(name: .customLong("ready-by"), help: "When it should be warm. Starts early to get there.")
    var readyBy: String?

    @Option(help: "daily (default), weekdays, weekends, or days such as mon,wed,fri.")
    var days = "daily"

    @Option(name: .shortAndLong, help: "cozy (default), warm or toasty.")
    var preset = Preset.cozy

    @Option(name: .shortAndLong, help: "Custom target in °C. Overrides --preset.")
    var target: Double?

    @Option(name: .shortAndLong, help: "How long to run, e.g. 45m or 1h (max 2h). Default: 45m.")
    var duration: String?

    func validate() throws {
        guard (time == nil) != (readyBy == nil) else {
            throw ValidationError("Give either a start time (sahara schedule add 8:30) or --ready-by 8:30.")
        }
        if let text = time ?? readyBy, ClockTime.parse(text) == nil {
            throw ValidationError("'\(text)' is not a time. Try 8:30, 20:15 or 7pm.")
        }
        if ScheduleDays.parse(days) == nil {
            throw ValidationError("'\(days)' is not a set of days. Try daily, weekdays, weekends or mon,wed,fri.")
        }
        if let duration {
            do {
                _ = try SessionDuration.parse(duration)
            } catch {
                throw ValidationError(error.description)
            }
        }
        if let target, !target.isFinite {
            throw ValidationError("--target must be a number.")
        }
    }

    /// The schedule these arguments describe, on a Mac that steers by `mode`.
    func makeSchedule(mode: HeatMode) throws -> WarmupSchedule {
        if mode == .cpu && target != nil {
            throw ValidationError(StartCommand.targetNeedsBatterySensor)
        }
        let days = ScheduleDays.parse(days) ?? .daily
        let seconds = try duration.map { try SessionDuration.parse($0) }
        if let readyBy, let ready = ClockTime.parse(readyBy) {
            let schedule = WarmupSchedule.ready(
                by: ready, days: days, mode: mode, preset: preset, target: target, duration: seconds)
            guard schedule.lastsUntilReady else {
                throw ValidationError(
                    "Warming takes about \(Int(mode.warmUpLead / 60)) minutes, so --duration \(duration ?? "") "
                        + "would end before \(ready). "
                        + "Use at least \(Int(mode.warmUpLead / 60))m, or leave --duration out.")
            }
            return schedule
        }
        guard let time, let start = ClockTime.parse(time) else {
            throw ValidationError("Give either a start time (sahara schedule add 8:30) or --ready-by 8:30.")
        }
        return WarmupSchedule(
            start: start, days: days, mode: mode, preset: preset, target: target, duration: seconds)
    }

    func run() throws {
        let terminal = Terminal()
        let updated = ScheduleStore.standard().migrateLegacyJobs()
        if updated > 0 {
            terminal.line("Updated \(updated) scheduled warm-up\(updated == 1 ? "" : "s") for this version of Sahara.")
        }
        let mode = HeatMode.detect(from: HIDTemperatureSource())
        let schedule = try makeSchedule(mode: mode)
        if let target, SafetyLimits.clampTarget(target, for: mode).wasClamped {
            terminal.warn(
                "Target \(Format.celsius(target)) is outside the safe range; "
                    + "using \(Format.celsius(schedule.targetCelsius)).")
        }

        guard let executable = ExecutableLocator.current() else {
            terminal.error("Couldn't work out where sahara is installed. Run it by its full path.")
            throw ExitCode(1)
        }
        if ExecutableLocator.isDevelopmentBuild(executable) {
            terminal.warn(
                "This schedule runs a development build (\(executable)), which moves on a clean build. "
                    + "Install Sahara and add the schedule again for a stable path.")
        }

        let store = ScheduleStore.standard()
        do {
            try store.add(schedule, executable: executable)
        } catch {
            terminal.error(error.description)
            throw ExitCode(1)
        }

        let what = schedule.target == nil ? schedule.preset.rawValue : "custom"
        var headline =
            "Scheduled: \(what) warm-up to \(Format.celsius(schedule.targetCelsius)) "
            + "at \(schedule.start) \(Self.on(schedule.days)), for \(Format.clock(schedule.duration))"
        if readyBy != nil { headline += ", warm by about \(schedule.readyAt)" }
        terminal.line(headline + ".")
        terminal.line("  Log: \(Self.tilde(store.logURL(for: schedule).path))")
        terminal.line("")
        terminal.line("It runs only while the Mac is awake and plugged in. To wake it for the warm-up, run:")
        let (wake, offset) = schedule.start.adding(minutes: -1)
        terminal.line("  sudo pmset repeat wakeorpoweron \(schedule.days.shifted(by: offset).pmsetCode) \(wake):00")
        terminal.line("macOS keeps one repeating wake time, so this replaces any you set before.")
    }

    static func on(_ days: ScheduleDays) -> String {
        days.isDaily ? "every day" : "on \(days)"
    }

    static func tilde(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}
