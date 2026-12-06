import ArgumentParser

struct ScheduleCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "schedule",
        abstract: "Warm up automatically at set times.",
        discussion: """
            Schedules are per-user launchd jobs, so they need no admin rights and
            survive restarts. Each one runs a normal unattended session: it starts
            only while the Mac is awake and on AC power, and every safety check applies.
            """,
        subcommands: [ScheduleAddCommand.self, ScheduleListCommand.self, ScheduleRemoveCommand.self],
        defaultSubcommand: ScheduleListCommand.self
    )
}
