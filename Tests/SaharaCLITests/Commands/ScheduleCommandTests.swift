import Testing

@testable import SaharaCLI

@Suite("Schedule command arguments")
struct ScheduleCommandTests {
    @Test(arguments: [
        ["8:30"], ["--ready-by", "9:00", "--days", "weekdays"],
        ["7pm", "--days", "mon,wed,fri", "--preset", "warm", "--duration", "1h"],
        ["6:00", "-t", "35"],
    ])
    func acceptsValidSchedules(arguments: [String]) {
        #expect(throws: Never.self) { _ = try ScheduleAddCommand.parse(arguments) }
    }

    @Test(arguments: [
        [], ["8:30", "--ready-by", "9:00"], ["25:00"], ["8"], ["8:30", "--days", "someday"],
        ["8:30", "--duration", "3h"], ["8:30", "--mode", "cpu"], ["8:30", "-m", "gpu"],
    ])
    func rejectsInvalidSchedules(arguments: [String]) {
        #expect(throws: (any Error).self) { _ = try ScheduleAddCommand.parse(arguments) }
    }

    @Test func removeNeedsATimeOrAllButNotBoth() {
        #expect(throws: Never.self) { _ = try ScheduleRemoveCommand.parse(["8:30"]) }
        #expect(throws: Never.self) { _ = try ScheduleRemoveCommand.parse(["--all"]) }
        #expect(throws: (any Error).self) { _ = try ScheduleRemoveCommand.parse([]) }
        #expect(throws: (any Error).self) { _ = try ScheduleRemoveCommand.parse(["8:30", "--all"]) }
        #expect(throws: (any Error).self) { _ = try ScheduleRemoveCommand.parse(["noon"]) }
    }
}
