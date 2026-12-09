import Testing

@testable import SaharaCore

@Suite("GPU batch sizing")
struct GPUBatchSizingTests {
    let limit = GPULoadGenerator.maximumBatchSeconds

    @Test func growsWhenEightTimesTheWorkStillFits() {
        #expect(GPULoadGenerator.nextSizeIndex(0, measuredSeconds: limit / 10) == 1)
    }

    @Test func shrinksWhenABatchRunsLong() {
        #expect(GPULoadGenerator.nextSizeIndex(2, measuredSeconds: limit * 2) == 1)
    }

    @Test func holdsInBetween() {
        #expect(GPULoadGenerator.nextSizeIndex(1, measuredSeconds: limit / 2) == 1)
    }

    @Test func staysWithinTheSizeList() {
        #expect(GPULoadGenerator.nextSizeIndex(0, measuredSeconds: 1) == 0)
        let largest = GPULoadGenerator.matrixSizes.count - 1
        #expect(GPULoadGenerator.nextSizeIndex(largest, measuredSeconds: 0) == largest)
    }
}
