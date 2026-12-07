import Foundation
import Testing

@testable import SaharaCore

@Suite("Heat kernel")
struct HeatKernelTests {
    @Test func doesRealWork() {
        var kernel = HeatKernel()
        let before = kernel.checksum
        kernel.run(rounds: 1_000)
        #expect(kernel.checksum != before)
    }

    @Test func staysFiniteAndConvergesHoweverLongItRuns() {
        var kernel = HeatKernel()
        for _ in 0..<200 { kernel.run(rounds: 10_000) }
        #expect(kernel.checksum.isFinite)
        // Every one of the 64 lanes converges to 1.
        #expect(abs(kernel.checksum - 64) < 0.01)
    }

    @Test func zeroRoundsChangeNothing() {
        var kernel = HeatKernel()
        let before = kernel.checksum
        kernel.run(rounds: 0)
        #expect(kernel.checksum == before)
    }

    @Test func aBatchIsShortEnoughToKeepTheDutyPrecise() {
        var kernel = HeatKernel()
        kernel.run(rounds: 500)  // Warm up.
        let start = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<100 { kernel.run(rounds: 500) }
        let perBatch = Double(DispatchTime.now().uptimeNanoseconds - start) / 100
        // Debug builds run unoptimised and CI may be busy, so the bound is loose:
        // 5 ms is still only 5% of a 100 ms period. Release batches take ~1 µs.
        #expect(perBatch < 5_000_000)
    }
}
