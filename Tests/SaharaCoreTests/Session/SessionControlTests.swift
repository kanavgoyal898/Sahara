import Testing

@testable import SaharaCore

@Suite("Session control")
struct SessionControlTests {
    @Test func clampsInitialTarget() {
        #expect(SessionControl(targetCelsius: 500).targetCelsius == SafetyLimits.targetCeiling)
        #expect(SessionControl(targetCelsius: -5).targetCelsius == SafetyLimits.targetFloor)
    }

    @Test func adjustingTargetStaysWithinSafeRange() {
        let control = SessionControl(targetCelsius: 84)
        #expect(control.adjustTarget(by: 1) == 85)
        #expect(control.adjustTarget(by: 1) == 85)
        #expect(control.setTarget(30) == SafetyLimits.targetFloor)
        #expect(control.adjustTarget(by: -1) == SafetyLimits.targetFloor)
    }

    @Test func togglesPause() {
        let control = SessionControl(targetCelsius: 70)
        #expect(!control.isPaused)
        #expect(control.togglePause())
        #expect(!control.togglePause())
    }

    @Test func recordsStopRequest() {
        let control = SessionControl(targetCelsius: 70)
        #expect(!control.isStopRequested)
        control.requestStop()
        #expect(control.isStopRequested)
    }
}
