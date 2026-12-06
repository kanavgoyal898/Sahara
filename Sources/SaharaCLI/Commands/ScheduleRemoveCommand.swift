import ArgumentParser
import SaharaCore

struct ScheduleRemoveCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "remove",
        abstract: "Remove scheduled warm-ups.",
        discussion: """
            Removes every warm-up that starts at the given time, on any days. If none
            start then, removes those that are warm by then (added with --ready-by).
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

    func run() throws {
        let terminal = Terminal()
        let updated = ScheduleStore.standard().migrateLegacyJobs()
        if updated > 0 {
            terminal.line("Updated \(updated) scheduled warm-up\(updated == 1 ? "" : "s") for this version of Sahara.")
        }
        let store = ScheduleStore.standard()
        let schedules = store.list()
        let matches: [WarmupSchedule]
        if all {
            matches = schedules
        } else {
            let time = ClockTime.parse(time ?? "")
            let starting = schedules.filter { $0.start == time }
            matches = starting.isEmpty ? schedules.filter { $0.readyAt == time } : starting
        }
        guard !matches.isEmpty else {
            terminal.line(all ? "No warm-ups scheduled." : "No warm-up is scheduled at \(time ?? "").")
            if !all { throw ExitCode(1) }
            return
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
