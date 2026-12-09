import Testing

@testable import SaharaCore

@Suite("GPU operands")
struct GPUOperandTests {
    let values = GPULoadGenerator.randomOperands(count: 100_000, seed: 1)

    @Test func staysWithinRangeAndFinite() {
        #expect(values.allSatisfy { $0.isFinite && abs($0) <= 0.1 })
    }

    @Test func coversTheRangeWithBalancedSigns() {
        let negative = values.filter { $0 < 0 }.count
        #expect(abs(Double(negative) / Double(values.count) - 0.5) < 0.01)
        #expect(values.min()! < -0.099 && values.max()! > 0.099)
        let mean = values.reduce(0, +) / Float(values.count)
        #expect(abs(mean) < 0.001)
    }

    @Test func variesFromOneValueToTheNext() {
        // Few repeats: the multipliers see new bits almost every operand.
        #expect(Set(values.map(\.bitPattern)).count > 95_000)
    }

    @Test func isDeterministicPerSeedAndDiffersAcrossSeeds() {
        #expect(GPULoadGenerator.randomOperands(count: 1_000, seed: 1) == Array(values.prefix(1_000)))
        #expect(GPULoadGenerator.randomOperands(count: 1_000, seed: 2) != Array(values.prefix(1_000)))
    }

    @Test func emptyRequestGivesNoValues() {
        #expect(GPULoadGenerator.randomOperands(count: 0, seed: 1).isEmpty)
    }
}
