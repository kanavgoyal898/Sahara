import ArgumentParser
import Foundation
import SaharaCore

struct ScheduleListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(commandName: "list", abstract: "Show scheduled warm-ups.")

    func run() throws {
        let terminal = Terminal()
        let updated = ScheduleStore.standard().migrateLegacyJobs()
        if updated > 0 {
            terminal.line("Updated \(updated) scheduled warm-up\(updated == 1 ? "" : "s") for this version of Sahara.")
        }
        let entries = ScheduleStore.standard().entries(mode: .detect(from: HIDTemperatureSource()))
        guard !entries.isEmpty else {
            terminal.line("No warm-ups scheduled. Add one with: sahara schedule add 8:30")
            return
        }
        terminal.line("Scheduled warm-ups")
        for (schedule, executable) in entries {
            terminal.line("  " + Self.row(schedule))
            if let executable, !FileManager.default.isExecutableFile(atPath: executable) {
                terminal.warn("the \(schedule.start) warm-up runs \(executable), which no longer exists. Add it again.")
            }
        }
    }

    static func row(_ schedule: WarmupSchedule) -> String {
        let what = schedule.target == nil ? schedule.preset.rawValue : "custom"
        let columns = [
            "\(schedule.start)",
            TextLayout.padRight(schedule.days.description, to: 13),
            TextLayout.padRight(what, to: 8),
            TextLayout.padRight(Format.celsius(schedule.targetCelsius), to: 8),
            "for \(Format.clock(schedule.duration))",
        ]
        return columns.joined(separator: "  ")
    }
}
