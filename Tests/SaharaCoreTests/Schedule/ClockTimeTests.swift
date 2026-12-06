import Testing

@testable import SaharaCore

@Suite("Clock time")
struct ClockTimeTests {
    @Test(arguments: [
        ("8:30", 8, 30), ("08:30", 8, 30), ("20:15", 20, 15), ("0:00", 0, 0), ("23:59", 23, 59),
        ("7pm", 19, 0), ("8:30am", 8, 30), ("12:05 AM", 0, 5), ("12pm", 12, 0), (" 9:00 ", 9, 0),
    ])
    func parsesCommonFormats(text: String, hour: Int, minute: Int) {
        #expect(ClockTime.parse(text) == ClockTime(hour: hour, minute: minute))
    }

    @Test(arguments: ["8", "24:00", "8:60", "8:5", "13pm", "0am", "8:30:00", "", "noon", "-1:00", "８:30"])
    func rejectsInvalidOrAmbiguousTimes(text: String) {
        #expect(ClockTime.parse(text) == nil)
    }

    @Test func addingWrapsAcrossMidnight() {
        let early = ClockTime(hour: 0, minute: 15)!
        #expect(early.adding(minutes: -30) == (ClockTime(hour: 23, minute: 45)!, -1))
        #expect(ClockTime(hour: 23, minute: 50)!.adding(minutes: 20) == (ClockTime(hour: 0, minute: 10)!, 1))
        #expect(ClockTime(hour: 9, minute: 0)!.adding(minutes: -30) == (ClockTime(hour: 8, minute: 30)!, 0))
    }

    @Test func describesAsTwentyFourHour() {
        #expect(ClockTime(hour: 7, minute: 5)!.description == "07:05")
    }
}
