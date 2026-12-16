import Testing

@testable import SaharaCore

@Suite("Warm-up schedule")
struct WarmupScheduleTests {
    let eight = ClockTime.at(8, 0)

    @Test func defaultsToACozyChassisWarmUpOfTheModesLength() {
        let schedule = WarmupSchedule(start: eight)
        #expect(schedule.mode == .chassis)
        #expect(schedule.targetCelsius == Preset.cozy.target(for: .chassis))
        #expect(schedule.duration == HeatMode.chassis.defaultDuration)
        #expect(schedule.days == .daily)
    }

    @Test func readyByStartsEarlyByTheModesLead() {
        let chassis = WarmupSchedule.ready(by: ClockTime.at(8, 30))
        #expect(chassis.start == eight)
        #expect(chassis.readyAt == ClockTime(hour: 8, minute: 30))
    }

    @Test func readyByJustAfterMidnightMovesToThePreviousDays() {
        let schedule = WarmupSchedule.ready(by: ClockTime.at(0, 10), days: .weekdays)
        #expect(schedule.start == ClockTime(hour: 23, minute: 40))
        #expect(schedule.days.weekdays == [7, 1, 2, 3, 4])
    }

    @Test func customTargetsAreClampedToTheModesRange() {
        #expect(WarmupSchedule(start: eight, target: 50).targetCelsius == SafetyLimits.chassisTargetCeiling)
        #expect(WarmupSchedule(start: eight, target: 35).targetCelsius == 35)
    }

    @Test func argumentsRunAnUnattendedSession() {
        let schedule = WarmupSchedule(start: eight, preset: .warm, duration: 3600)
        #expect(
            schedule.arguments == [
                "start", "--no-interactive", "--preset", "warm", "--duration", "60m",
            ])
        let custom = WarmupSchedule(start: eight, target: 35.5, duration: 90)
        #expect(custom.arguments.suffix(4) == ["--target", "35.5", "--duration", "90s"])
    }

    @Test func argumentsRoundTrip() {
        for schedule in [
            WarmupSchedule(start: eight, preset: .toasty, duration: 5400),
            WarmupSchedule(start: eight, days: .weekends, target: 33, duration: 1200),
        ] {
            #expect(
                WarmupSchedule(arguments: schedule.arguments, start: schedule.start, days: schedule.days) == schedule)
        }
        #expect(WarmupSchedule(arguments: ["status"], start: eight, days: .daily) == nil)
        // Schedules saved by older versions carried --mode; they still load.
        let legacy = ["start", "--no-interactive", "--mode", "cpu", "--preset", "warm", "--duration", "45m"]
        #expect(WarmupSchedule(arguments: legacy, start: eight, days: .daily)?.preset == .warm)
    }

    @Test func labelsAreUniquePerStartAndDays() {
        let weekdays = WarmupSchedule(start: eight, days: .weekdays)
        #expect(weekdays.label == WarmupSchedule.labelPrefix + "0800.weekdays")
        #expect(weekdays.label != WarmupSchedule(start: eight).label)
        #expect(weekdays.label == WarmupSchedule(start: eight, days: .weekdays, preset: .toasty).label)
    }

    @Test(arguments: [(8, 30), (8, 31), (8, 40), (8, 29)])
    func aJobNearItsTimeIsNotMissed(hour: Int, minute: Int) {
        let label = WarmupSchedule(start: .at(8, 30), days: .weekdays).label
        #expect(WarmupSchedule.missedStart(label: label, now: .at(hour, minute)) == nil)
    }

    @Test(arguments: [(8, 41), (19, 0), (23, 59), (3, 0)])
    func aJobStartedLongAfterItsTimeIsMissed(hour: Int, minute: Int) {
        let label = WarmupSchedule(start: .at(8, 30)).label
        #expect(WarmupSchedule.missedStart(label: label, now: .at(hour, minute)) == .at(8, 30))
    }

    @Test func latenessWrapsAroundMidnight() {
        let label = WarmupSchedule(start: .at(23, 55)).label
        #expect(WarmupSchedule.missedStart(label: label, now: .at(0, 5)) == nil)
        #expect(WarmupSchedule.missedStart(label: label, now: .at(0, 6)) == .at(23, 55))
    }

    @Test(arguments: [
        nil, "", "0", "application.com.apple.Terminal.1", WarmupSchedule.labelPrefix + "soon",
        WarmupSchedule.labelPrefix + "9999.daily",
    ])
    func onlySaharasJobsCanBeMissed(label: String?) {
        #expect(WarmupSchedule.missedStart(label: label, now: .at(19)) == nil)
    }
}
