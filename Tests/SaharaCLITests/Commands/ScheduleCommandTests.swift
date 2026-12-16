import SaharaCore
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

    @Test func removeMatchesStartTimesOnly() throws {
        let start = try #require(ClockTime.parse("8:30"))
        let ready = try #require(ClockTime.parse("9:00"))
        let schedules = [WarmupSchedule(start: start)]
        #expect(ScheduleRemoveCommand.matches(schedules, startingAt: start) == schedules)
        #expect(ScheduleRemoveCommand.matches(schedules, startingAt: ready).isEmpty)
    }

    @Test func removeSuggestsTheScheduleThatIsWarmByThen() throws {
        let start = try #require(ClockTime.parse("8:30"))
        let ready = try #require(ClockTime.parse("9:00"))
        let schedules = [WarmupSchedule(start: start), WarmupSchedule(start: start, days: .weekends)]
        let hints = ScheduleRemoveCommand.hints(schedules, readyAt: ready)
        #expect(hints.count == 1)  // One command removes both.
        #expect(hints.first?.contains("sahara schedule remove 08:30") == true)
        #expect(ScheduleRemoveCommand.hints(schedules, readyAt: start).isEmpty)
    }

    @Test func removeNeedsATimeOrAllButNotBoth() {
        #expect(throws: Never.self) { _ = try ScheduleRemoveCommand.parse(["8:30"]) }
        #expect(throws: Never.self) { _ = try ScheduleRemoveCommand.parse(["--all"]) }
        #expect(throws: (any Error).self) { _ = try ScheduleRemoveCommand.parse([]) }
        #expect(throws: (any Error).self) { _ = try ScheduleRemoveCommand.parse(["8:30", "--all"]) }
        #expect(throws: (any Error).self) { _ = try ScheduleRemoveCommand.parse(["noon"]) }
    }
}
