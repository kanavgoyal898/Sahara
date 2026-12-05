import Testing

@testable import SaharaCLI

@Suite("Sparkline")
struct SparklineTests {
    @Test func padsShortSeriesOnTheLeft() {
        let line = Sparkline.render([50, 60], width: 5)
        #expect(line.count == 5)
        #expect(line.hasPrefix("   "))
    }

    @Test func keepsOnlyTheNewestValues() {
        // The leading 100 would set the scale if it weren't dropped.
        let line = Sparkline.render([100, 100, 40, 80], width: 2)
        #expect(line == "▁█")
    }

    @Test func spansLowestToHighestLevel() {
        #expect(Sparkline.render([40, 80], width: 2) == "▁█")
    }

    @Test func flatSeriesSitsInTheMiddle() {
        let line = Sparkline.render([60, 60, 60], width: 3)
        #expect(Set(line).count == 1)
        #expect(line.first != "▁" && line.first != "█")
    }

    @Test func handlesEmptyInput() {
        #expect(Sparkline.render([], width: 3) == "   ")
        #expect(Sparkline.render([1], width: 0).isEmpty)
    }
}
