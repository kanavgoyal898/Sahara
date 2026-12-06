import Foundation
import Testing

@testable import SaharaCore

@Suite("Launch agent")
struct LaunchAgentTests {
    let schedule = WarmupSchedule(start: ClockTime(hour: 7, minute: 45)!, days: .weekdays, preset: .warm)

    @Test func describesAWeeklyCalendarJob() throws {
        let plist = LaunchAgent.propertyList(for: schedule, executable: "/opt/homebrew/bin/sahara", logFile: "/l.log")
        #expect(plist["Label"] as? String == schedule.label)
        #expect((plist["ProgramArguments"] as? [String])?.first == "/opt/homebrew/bin/sahara")
        let intervals = try #require(plist["StartCalendarInterval"] as? [[String: Int]])
        #expect(intervals.count == 5)
        #expect(intervals.allSatisfy { $0["Hour"] == 7 && $0["Minute"] == 45 })
        #expect(intervals.compactMap { $0["Weekday"] } == [1, 2, 3, 4, 5])
        #expect(plist["RunAtLoad"] as? Bool == false)
    }

    @Test func dailyJobsUseOneIntervalWithoutAWeekday() throws {
        let daily = WarmupSchedule(start: ClockTime(hour: 7, minute: 45)!)
        let plist = LaunchAgent.propertyList(for: daily, executable: "/s", logFile: "/l")
        let intervals = try #require(plist["StartCalendarInterval"] as? [[String: Int]])
        #expect(intervals == [["Hour": 7, "Minute": 45]])
    }

    @Test(arguments: [ScheduleDays.daily, .weekdays, .weekends, ScheduleDays([2, 7])!])
    func roundTripsThroughAPropertyListFile(days: ScheduleDays) throws {
        let original = WarmupSchedule(start: ClockTime(hour: 6, minute: 5)!, days: days, mode: .cpu, target: 68)
        let data = try LaunchAgent.encode(LaunchAgent.propertyList(for: original, executable: "/s", logFile: "/l"))
        #expect(LaunchAgent.decode(data) == original)
        #expect(LaunchAgent.executable(in: data) == "/s")
    }

    @Test func ignoresOtherJobs() throws {
        let other: [String: Any] = [
            "Label": "com.example.other", "ProgramArguments": ["/bin/true"],
            "StartCalendarInterval": [["Hour": 1, "Minute": 0]],
        ]
        #expect(LaunchAgent.decode(try LaunchAgent.encode(other)) == nil)
        #expect(LaunchAgent.decode(Data("not a plist".utf8)) == nil)
    }
}
