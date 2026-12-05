import SaharaCore
import Testing

@testable import SaharaCLI

@Suite("Key commands")
struct KeyCommandTests {
    @Test func mapsKeysToCommands() {
        #expect(KeyCommand(.up) == .adjustTarget(by: 1))
        #expect(KeyCommand(.character("-")) == .adjustTarget(by: -1))
        #expect(KeyCommand(.character("2")) == .selectPreset(.warm))
        #expect(KeyCommand(.character(" ")) == .togglePause)
        #expect(KeyCommand(.character("q")) == .quit)
        #expect(KeyCommand(.interrupt) == .quit)
        #expect(KeyCommand(.character("x")) == nil)
    }

    @Test func adjustingNeverLeavesTheSafeRange() {
        let control = SessionControl(targetCelsius: SafetyLimits.targetCeiling)
        _ = KeyCommand.adjustTarget(by: 1).apply(to: control)
        #expect(control.targetCelsius == SafetyLimits.targetCeiling)
    }

    @Test func appliesPresetPauseAndQuit() {
        let control = SessionControl(targetCelsius: 60)
        _ = KeyCommand.selectPreset(.toasty).apply(to: control)
        #expect(control.targetCelsius == Preset.toasty.target(for: .cpu))
    }

    @Test func presetKeysUseTheSessionsMode() {
        let control = SessionControl(targetCelsius: 32, mode: .chassis)
        _ = KeyCommand.selectPreset(.toasty).apply(to: control)
        #expect(control.targetCelsius == Preset.toasty.target(for: .chassis))
        _ = KeyCommand.adjustTarget(by: 10).apply(to: control)
        #expect(control.targetCelsius == SafetyLimits.chassisTargetCeiling)
        #expect(KeyCommand.togglePause.apply(to: control).hasPrefix("Paused"))
        #expect(control.isPaused)
        _ = KeyCommand.quit.apply(to: control)
        #expect(control.isStopRequested)
    }
}
