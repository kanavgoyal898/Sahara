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

    @Test func readyByNeedsASessionThatLastsUntilThen() throws {
        func schedule(_ duration: String, mode: HeatMode = .chassis) throws -> WarmupSchedule {
            try ScheduleAddCommand.parse(["--ready-by", "9:00", "--duration", duration]).makeSchedule(mode: mode)
        }
        #expect(throws: (any Error).self) { try schedule("10m") }
        #expect(throws: (any Error).self) { try schedule("29m") }
        #expect(throws: Never.self) { try schedule("30m") }
        #expect(throws: Never.self) { try schedule("10m", mode: .cpu) }  // The CPU is warm in 5 minutes.
        // A plain start time makes no promise about when it's warm.
        #expect(throws: Never.self) {
            try ScheduleAddCommand.parse(["8:30", "--duration", "10m"]).makeSchedule(mode: .chassis)
        }
    }

    @Test func customTargetsNeedABatterySensor() throws {
        let command = try ScheduleAddCommand.parse(["8:30", "--target", "35"])
        #expect(try command.makeSchedule(mode: .chassis).targetCelsius == 35)
        #expect(throws: (any Error).self) { try command.makeSchedule(mode: .cpu) }
    }

    @Test func presetsFollowTheMode() throws {
        let schedule = try ScheduleAddCommand.parse(["--ready-by", "9:00"]).makeSchedule(mode: .cpu)
        #expect(schedule.targetCelsius == Preset.cozy.target(for: .cpu))
        #expect(schedule.start.description == "08:55")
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
