import Testing

@testable import SaharaCore

@Suite("GPU batch sizing")
struct GPUBatchSizingTests {
    @Test func growsShortBatchesAndShrinksLongOnes() {
        let target = GPULoadGenerator.batchSeconds
        #expect(GPULoadGenerator.nextRounds(1_000, measuredSeconds: target / 4) == 2_000)  // At most 2x.
        #expect(GPULoadGenerator.nextRounds(1_000, measuredSeconds: target * 4) == 500)  // At most halved.
        #expect(GPULoadGenerator.nextRounds(1_000, measuredSeconds: target) == 1_000)
    }

    @Test func staysWithinBounds() {
        #expect(GPULoadGenerator.nextRounds(16, measuredSeconds: 1) == 16)
        #expect(
            GPULoadGenerator.nextRounds(GPULoadGenerator.maximumRounds, measuredSeconds: 0)
                == GPULoadGenerator.maximumRounds)
        #expect(GPULoadGenerator.nextRounds(1_000_000, measuredSeconds: 0.000_001) == GPULoadGenerator.maximumRounds)
        #expect(GPULoadGenerator.nextRounds(100, measuredSeconds: 0) == 200)
    }
}
