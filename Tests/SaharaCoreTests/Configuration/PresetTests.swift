import Testing

@testable import SaharaCore

@Suite("Presets")
struct PresetTests {
    @Test(arguments: HeatMode.allCases)
    func presetsStayWithinTheModesSafeRange(mode: HeatMode) {
        for preset in Preset.allCases {
            #expect(mode.targetRange.contains(preset.target(for: mode)))
        }
    }

    @Test(arguments: HeatMode.allCases)
    func presetsAreOrderedFromCoolestToWarmest(mode: HeatMode) {
        let targets = Preset.allCases.map { $0.target(for: mode) }
        #expect(targets == targets.sorted())
    }

    @Test func matchesTargetsPerMode() {
        #expect(Preset.matching(34, mode: .chassis) == .warm)
        #expect(Preset.matching(72, mode: .cpu) == .warm)
        #expect(Preset.matching(72, mode: .chassis) == nil)
    }

    @Test func chassisTargetsStayBelowTheBatteryEmergencyStop() {
        #expect(HeatMode.chassis.targetRange.upperBound < SafetyLimits().batteryAbortCelsius)
    }
}
