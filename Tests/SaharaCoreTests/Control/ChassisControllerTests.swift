import Testing

@testable import SaharaCore

@Suite("Chassis controller")
struct ChassisControllerTests {
    @Test func raisesTheCPUAimWhileTheChassisIsCool() {
        var controller = ChassisController(initialAim: 65)
        let aim = controller.update(target: 34, chassis: 30, fanLoad: 0, dt: 10)
        #expect(aim == 65 + 0.15 * 4 * 10)
    }

    @Test func lowersTheAimFasterThanItRaisesIt() {
        var rising = ChassisController(initialAim: 70)
        var falling = ChassisController(initialAim: 70)
        let up = rising.update(target: 34, chassis: 33, fanLoad: 0, dt: 1) - 70
        let down = 70 - falling.update(target: 34, chassis: 35, fanLoad: 0, dt: 1)
        #expect(abs(down - up * 3) < 1e-9)
    }

    @Test func stopsRisingButDoesNotFallWhenFansSpeedUp() {
        var controller = ChassisController(initialAim: 70)
        #expect(controller.update(target: 36, chassis: 30, fanLoad: 0.95, dt: 4) == 70)
        #expect(controller.fansAreLimiting(0.95))
        #expect(controller.fansAreLimiting(0.5))
        #expect(!controller.fansAreLimiting(0.2))
        #expect(!controller.fansAreLimiting(nil))
    }

    @Test func stillFallsWhenTheChassisIsOverTargetWithBusyFans() {
        var controller = ChassisController(initialAim: 70)
        #expect(controller.update(target: 30, chassis: 32, fanLoad: 0.95, dt: 1) < 70)
    }

    @Test func holdsTheAimWithoutAChassisReading() {
        var controller = ChassisController(initialAim: 70)
        #expect(controller.update(target: 36, chassis: nil, fanLoad: 0, dt: 10) == 70)
    }

    @Test func aimNeverLeavesItsRange() {
        var controller = ChassisController()
        for _ in 0..<1_000 { _ = controller.update(target: 37, chassis: 20, fanLoad: 0, dt: 1) }
        #expect(controller.aimCelsius == SafetyLimits.targetCeiling - 3)
        for _ in 0..<1_000 { _ = controller.update(target: 30, chassis: 40, fanLoad: 1, dt: 1) }
        #expect(controller.aimCelsius == 55)
    }

    @Test func effortCapTapersToZeroAboveTheTarget() {
        let cap = { ChassisController.effortCap(target: 34, chassis: $0) }
        #expect(cap(20) == 1)
        #expect(cap(34) == 1)
        #expect(cap(34.5) == 0.5)
        #expect(cap(34 + ChassisController.overshootMargin) == 0)
        #expect(cap(39) == 0)
        #expect(cap(nil) == 1)
    }

    @Test func heatingIsCutWellBeforeTheBatteryStop() {
        let hottest = SafetyLimits.chassisTargetCeiling + ChassisController.overshootMargin
        #expect(hottest < SafetyLimits().batteryAbortCelsius)
    }
}
