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

    @Test func multiRowChartsStackFromTheBottom() {
        let rows = Sparkline.rows([40, 80], width: 2, height: 3)
        #expect(rows.count == 3)
        #expect(rows.allSatisfy { $0.count == 2 })
        // The lowest value is a sliver on the bottom row; the highest fills every row.
        #expect(rows == [" █", " █", "▁█"])
    }

    @Test func oneRowChartMatchesRender() {
        let values: [Double] = [50, 52, 61, 58, 70]
        #expect(Sparkline.rows(values, width: 8, height: 1) == [Sparkline.render(values, width: 8)])
    }

    @Test func multiRowChartsPadAndHandleEmptyInput() {
        #expect(Sparkline.rows([], width: 3, height: 2) == ["   ", "   "])
        #expect(Sparkline.rows([1, 2], width: 4, height: 2).allSatisfy { $0.hasPrefix("  ") })
        #expect(Sparkline.rows([1], width: 3, height: 0).isEmpty)
    }

    @Test func handlesEmptyInput() {
        #expect(Sparkline.render([], width: 3) == "   ")
        #expect(Sparkline.render([1], width: 0).isEmpty)
    }
}
