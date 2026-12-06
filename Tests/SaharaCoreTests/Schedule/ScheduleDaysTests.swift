import Testing

@testable import SaharaCore

@Suite("Schedule days")
struct ScheduleDaysTests {
    @Test func parsesNamedSetsAndDayLists() {
        #expect(ScheduleDays.parse("daily") == .daily)
        #expect(ScheduleDays.parse("Weekdays") == .weekdays)
        #expect(ScheduleDays.parse("weekends") == .weekends)
        #expect(ScheduleDays.parse("mon, Wed,friday")?.weekdays == [1, 3, 5])
        #expect(ScheduleDays.parse("mon,mon")?.weekdays == [1])
    }

    @Test(arguments: ["", "someday", "mo", "mond", "funday", "mon,xyz"])
    func rejectsUnknownDays(text: String) {
        #expect(ScheduleDays.parse(text) == nil)
    }

    @Test func shiftingWrapsAroundTheWeek() {
        #expect(ScheduleDays.weekdays.shifted(by: -1).weekdays == [7, 1, 2, 3, 4])
        #expect(ScheduleDays.weekends.shifted(by: 1).weekdays == [7, 1])
        #expect(ScheduleDays.daily.shifted(by: -1) == .daily)
    }

    @Test func slugsAndCodes() {
        #expect(ScheduleDays.daily.slug == "daily")
        #expect(ScheduleDays.parse("fri,mon")?.slug == "mon-fri")
        #expect(ScheduleDays.weekdays.pmsetCode == "MTWRF")
        #expect(ScheduleDays.daily.pmsetCode == "MTWRFSU")
        #expect(ScheduleDays.parse("tue,sun")?.description == "Tue, Sun")
    }

    @Test func rejectsEmptyOrOutOfRangeSets() {
        #expect(ScheduleDays([]) == nil)
        #expect(ScheduleDays([0, 1]) == nil)
        #expect(ScheduleDays([8]) == nil)
    }
}
