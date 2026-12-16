import ArgumentParser
import SaharaCore

struct ScheduleRemoveCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "remove",
        abstract: "Remove scheduled warm-ups.",
        discussion: """
            Removes every warm-up that starts at the given time, on any days. For one
            added with --ready-by, give its start time: sahara schedule list shows it.
            """
    )

    @Argument(help: "Start time of the warm-up to remove, e.g. 8:30.")
    var time: String?

    @Flag(help: "Remove every scheduled warm-up.")
    var all = false

    func validate() throws {
        switch (time, all) {
        case (nil, false): throw ValidationError("Give a time (sahara schedule remove 8:30) or --all.")
        case (.some, true): throw ValidationError("Give a time or --all, not both.")
        default: break
        }
        if let time, ClockTime.parse(time) == nil {
            throw ValidationError("'\(time)' is not a time. Try 8:30, 20:15 or 7pm.")
        }
    }

    static func matches(_ schedules: [WarmupSchedule], startingAt time: ClockTime?) -> [WarmupSchedule] {
        schedules.filter { $0.start == time }
    }

    /// How to remove the warm-ups that are warm by `time`, in case the user gave
    /// the --ready-by time. Only suggested: a plain start time can match too.
    static func hints(_ schedules: [WarmupSchedule], readyAt time: ClockTime?) -> [String] {
        Set(schedules.filter { $0.readyAt == time }.map(\.start)).sorted().map {
            "The one that starts at \($0) is warm by then. To remove it: sahara schedule remove \($0)"
        }
    }

    func run() throws {
        let terminal = Terminal()
        let updated = ScheduleStore.standard().migrateLegacyJobs()
        if updated > 0 {
            terminal.line("Updated \(updated) scheduled warm-up\(updated == 1 ? "" : "s") for this version of Sahara.")
        }
        let store = ScheduleStore.standard()
        let schedules = store.list(mode: .detect(from: HIDTemperatureSource()))
        let matches: [WarmupSchedule]
        if all {
            matches = schedules
        } else {
            matches = Self.matches(schedules, startingAt: ClockTime.parse(time ?? ""))
        }
        guard !matches.isEmpty else {
            terminal.line(all ? "No warm-ups scheduled." : "No warm-up is scheduled at \(time ?? "").")
            if all { return }
            Self.hints(schedules, readyAt: ClockTime.parse(time ?? "")).forEach { terminal.line($0) }
            throw ExitCode(1)
        }
        do {
            try store.remove(matches)
        } catch {
            terminal.error(error.description)
            throw ExitCode(1)
        }
        for schedule in matches {
            terminal.line("Removed: " + ScheduleListCommand.row(schedule))
        }
    }
}
