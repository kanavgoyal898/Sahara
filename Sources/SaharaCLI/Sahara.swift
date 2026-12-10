import ArgumentParser

@main
struct Sahara: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sahara",
        abstract: "Gently warm your MacBook on cold days — without overheating it.",
        discussion: """
            Sahara puts a carefully controlled load on your CPU and GPU to warm the
            whole case toward a target temperature. It backs off near the target and
            stops immediately if macOS reports thermal pressure, the chip or battery gets
            too hot, Low Power Mode is on, or you're on battery without --allow-battery.
            """,
        version: "0.5.3",
        subcommands: [StartCommand.self, StatusCommand.self, ScheduleCommand.self, UpdateCommand.self],
        defaultSubcommand: StartCommand.self
    )
}
