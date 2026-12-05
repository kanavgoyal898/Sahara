import ArgumentParser
import SaharaCore

@main
struct Sahara: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sahara",
        abstract: "🏜️  Gently warm your MacBook on cold days — without overheating it.",
        discussion: """
            Sahara puts a carefully controlled load on your CPU and steers it toward a
            target temperature. It backs off near the target and stops immediately if
            macOS reports thermal pressure, the CPU or battery gets too hot, Low Power
            Mode is on, or you're on battery without --allow-battery.
            """,
        version: "0.1.0",
        subcommands: [Start.self, Status.self],
        defaultSubcommand: Start.self
    )
}

extension Preset: ExpressibleByArgument {}
