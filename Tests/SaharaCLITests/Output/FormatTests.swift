import SaharaCore
import Testing

@testable import SaharaCLI

@Suite("Formatting")
struct FormatTests {
    @Test func formatsClock() {
        #expect(Format.clock(65) == "01:05")
        #expect(Format.clock(3725) == "1:02:05")
        #expect(Format.clock(-3) == "00:00")
    }

    @Test func padsNumbers() {
        #expect(Format.padded(7, width: 3) == "  7")
        #expect(Format.padded(1234, width: 3) == "1234")
    }

    @Test func pluralisesCores() {
        #expect(Format.cores(1) == "1 core")
        #expect(Format.cores(9) == "9 cores")
    }

    @Test func describesPower() {
        #expect(Format.power(PowerStatus(isOnAC: true, batteryPercent: 80)) == "AC adapter, 80% charged")
        #expect(Format.power(PowerStatus(isOnAC: false, batteryPercent: nil)) == "battery")
    }

    @Test func labelsTargetsByPreset() {
        #expect(Dashboard.label(forTarget: Preset.warm.target(for: .cpu), mode: .cpu) == "warm")
        #expect(Dashboard.label(forTarget: Preset.warm.target(for: .chassis), mode: .chassis) == "warm")
        #expect(Dashboard.label(forTarget: 71, mode: .cpu) == "custom")
    }
}
