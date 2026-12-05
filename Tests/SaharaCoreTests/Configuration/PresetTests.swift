import Testing

@testable import SaharaCore

@Suite("Presets")
struct PresetTests {
    @Test func presetsStayWithinTheSafeTargetRange() {
        for preset in Preset.allCases {
            #expect((SafetyLimits.targetFloor...SafetyLimits.targetCeiling).contains(preset.targetCelsius))
        }
    }

    @Test func presetsAreOrderedFromCoolestToWarmest() {
        let targets = Preset.allCases.map(\.targetCelsius)
        #expect(targets == targets.sorted())
    }
}
