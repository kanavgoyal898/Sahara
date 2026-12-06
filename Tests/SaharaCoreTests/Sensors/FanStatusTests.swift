import Testing

@testable import SaharaCore

@Suite("Fan status")
struct FanStatusTests {
    @Test func loadIsZeroWhenOffOrAtMinimum() {
        #expect(FanReading(actual: 0, minimum: 2300, maximum: 6800).load == 0)
        #expect(FanReading(actual: 2300, minimum: 2300, maximum: 6800).load == 0)
    }

    @Test func loadScalesBetweenMinimumAndMaximum() {
        #expect(FanReading(actual: 4550, minimum: 2300, maximum: 6800).load == 0.5)
        #expect(FanReading(actual: 9000, minimum: 2300, maximum: 6800).load == 1)
        #expect(FanReading(actual: 3000, minimum: 3000, maximum: 3000).load == 0)
    }

    @Test func reportsTheBusiestFan() {
        let status = FanStatus(fans: [
            FanReading(actual: 2300, minimum: 2300, maximum: 6800),
            FanReading(actual: 4550, minimum: 2300, maximum: 6800),
        ])
        #expect(status.load == 0.5)
        #expect(status.fastestRPM == 4550)
        #expect(FanStatus(fans: []).load == nil)
    }
}
