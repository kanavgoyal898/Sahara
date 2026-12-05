import Testing

@testable import SaharaCore

@Suite("Heat controller")
struct HeatControllerTests {
    @Test func rampsUpGraduallyWhenCold() {
        var controller = HeatController()
        let first = controller.update(target: 70, current: 40, dt: 1, maxDuty: 1)
        #expect(first == 0.1)  // slew-limited, not a 0 → 100 % jump
        let second = controller.update(target: 70, current: 40, dt: 1, maxDuty: 1)
        #expect(abs(second - 0.2) < 1e-9)
    }

    @Test func eventuallyReachesFullDutyWhenFarBelowTarget() {
        var controller = HeatController()
        var duty = 0.0
        for _ in 0..<20 { duty = controller.update(target: 80, current: 40, dt: 1, maxDuty: 1) }
        #expect(duty == 1)
    }

    @Test func backsOffSmoothlyJustAboveTarget() {
        var controller = HeatController()
        var duty = 0.0
        for _ in 0..<120 { duty = controller.update(target: 70, current: 69, dt: 1, maxDuty: 1) }
        let above = controller.update(target: 70, current: 71, dt: 1, maxDuty: 1)
        #expect(above < duty)
        #expect(above > 0)  // no bang-bang drop to zero
    }

    @Test func cutsHeatingEntirelyWellAboveTarget() {
        var controller = HeatController()
        for _ in 0..<120 { _ = controller.update(target: 70, current: 60, dt: 1, maxDuty: 1) }
        #expect(controller.update(target: 70, current: 73, dt: 1, maxDuty: 1) == 0)
        #expect(controller.update(target: 70, current: 80, dt: 1, maxDuty: 1) == 0)
    }

    @Test func coolsDownWhenStuckAboveTarget() {
        var controller = HeatController()
        for _ in 0..<120 { _ = controller.update(target: 70, current: 60, dt: 1, maxDuty: 1) }
        var duty = 1.0
        for _ in 0..<120 { duty = controller.update(target: 70, current: 72, dt: 1, maxDuty: 1) }
        #expect(duty == 0)
    }

    @Test func neverExceedsSafetyCap() {
        var controller = HeatController()
        for _ in 0..<50 {
            let duty = controller.update(target: 80, current: 40, dt: 1, maxDuty: 0.3)
            #expect(duty <= 0.3)
        }
    }

    @Test func respectsALoweredCapImmediately() {
        var controller = HeatController()
        for _ in 0..<20 { _ = controller.update(target: 80, current: 40, dt: 1, maxDuty: 1) }
        #expect(controller.update(target: 80, current: 40, dt: 1, maxDuty: 0.3) == 0.3)
    }

    @Test func usesCapWhenTemperatureIsUnknown() {
        var controller = HeatController()
        var duty = 0.0
        for _ in 0..<10 { duty = controller.update(target: 70, current: nil, dt: 1, maxDuty: 0.4) }
        #expect(duty == 0.4)
    }

    @Test func outputIsAlwaysWithinUnitRange() {
        var controller = HeatController()
        for current in stride(from: 20.0, through: 110, by: 3.7) {
            let duty = controller.update(target: 70, current: current, dt: 0.5, maxDuty: 5)
            #expect((0...1).contains(duty))
        }
    }

    @Test func settlesNearTargetInSimulatedPlant() {
        // Crude first-order thermal model: heats with duty, cools toward ambient.
        var controller = HeatController()
        var temp = 45.0
        for _ in 0..<600 {
            let duty = controller.update(target: 70, current: temp, dt: 1, maxDuty: 1)
            temp += 0.5 * (duty * 60 + 45 - temp) * 0.1
        }
        #expect(abs(temp - 70) < 2.5)
    }
}
