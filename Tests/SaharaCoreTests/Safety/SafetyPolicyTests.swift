import Testing

@testable import SaharaCore

@Suite("Safety policy")
struct SafetyPolicyTests {
    let policy = SafetyPolicy()

    func readings(
        cpu: Double? = 60,
        battery: Double? = 30,
        thermal: ThermalLevel = .nominal,
        lowPower: Bool = false,
        power: PowerStatus = PowerStatus(isOnAC: true, batteryPercent: 80),
        failures: Int = 0
    ) -> Readings {
        Readings(
            cpuCelsius: cpu, batteryCelsius: battery, thermalLevel: thermal,
            isLowPowerModeEnabled: lowPower, power: power, consecutiveSensorFailures: failures)
    }

    @Test func proceedsAtFullDutyWhenEverythingIsNormal() {
        #expect(policy.evaluate(readings()) == .proceed(maxDuty: 1, warning: nil))
    }

    @Test(arguments: [94.9, 95, 120])
    func abortsWhenCPUReachesEmergencyLimit(cpu: Double) {
        let decision = policy.evaluate(readings(cpu: cpu))
        if cpu >= 95 {
            #expect(decision == .abort(.cpuTooHot(celsius: cpu)))
        } else {
            #expect(decision == .proceed(maxDuty: 1, warning: nil))
        }
    }

    @Test func abortsWhenBatteryIsTooHot() {
        #expect(policy.evaluate(readings(battery: 40)) == .abort(.batteryTooHot(celsius: 40)))
        #expect(policy.evaluate(readings(battery: 39.9)) == .proceed(maxDuty: 1, warning: nil))
    }

    @Test(arguments: [ThermalLevel.serious, .critical])
    func abortsUnderSeriousThermalPressure(level: ThermalLevel) {
        #expect(policy.evaluate(readings(thermal: level)) == .abort(.thermalPressure(level)))
    }

    @Test func capsDutyUnderFairThermalPressure() {
        guard case .proceed(let maxDuty, let warning) = policy.evaluate(readings(thermal: .fair)) else {
            Issue.record("expected proceed"); return
        }
        #expect(maxDuty == 0.3)
        #expect(warning != nil)
    }

    @Test func capsDutyWithoutCPUSensor() {
        guard case .proceed(let maxDuty, _) = policy.evaluate(readings(cpu: nil)) else {
            Issue.record("expected proceed"); return
        }
        #expect(maxDuty == 0.4)
    }

    @Test func appliesTheTightestCapWhenSeveralApply() {
        guard case .proceed(let maxDuty, _) = policy.evaluate(readings(cpu: nil, thermal: .fair)) else {
            Issue.record("expected proceed"); return
        }
        #expect(maxDuty == 0.3)
    }

    @Test func abortsInLowPowerModeUnlessAllowed() {
        #expect(policy.evaluate(readings(lowPower: true)) == .abort(.lowPowerMode))
        let permissive = SafetyPolicy(limits: SafetyLimits(allowLowPowerMode: true))
        #expect(permissive.evaluate(readings(lowPower: true)) == .proceed(maxDuty: 1, warning: nil))
    }

    @Test func lowPowerOptInDoesNotBypassThermalLimits() {
        let permissive = SafetyPolicy(limits: SafetyLimits(allowLowPowerMode: true))
        #expect(permissive.evaluate(readings(cpu: 95, lowPower: true)) == .abort(.cpuTooHot(celsius: 95)))
    }

    @Test func refusesBatteryPowerWithoutOptIn() {
        let onBattery = PowerStatus(isOnAC: false, batteryPercent: 90)
        #expect(policy.evaluate(readings(power: onBattery)) == .abort(.onBattery))
    }

    @Test func allowsBatteryWithOptInAboveMinimumCharge() {
        let policy = SafetyPolicy(limits: SafetyLimits(allowBattery: true))
        let ok = PowerStatus(isOnAC: false, batteryPercent: 30)
        let low = PowerStatus(isOnAC: false, batteryPercent: 29)
        let unknown = PowerStatus(isOnAC: false, batteryPercent: nil)
        #expect(policy.evaluate(readings(power: ok)) == .proceed(maxDuty: 1, warning: nil))
        #expect(policy.evaluate(readings(power: low)) == .abort(.lowBattery(percent: 29)))
        #expect(policy.evaluate(readings(power: unknown)) == .abort(.lowBattery(percent: 0)))
    }

    @Test func abortsAfterRepeatedSensorFailures() {
        #expect(policy.evaluate(readings(cpu: nil, failures: 2)) != .abort(.sensorFailure))
        #expect(policy.evaluate(readings(cpu: nil, failures: 3)) == .abort(.sensorFailure))
    }

    @Test(arguments: [
        (requested: 90.0, expected: 85.0, clamped: true),
        (requested: 85.0, expected: 85.0, clamped: false),
        (requested: 84.9, expected: 84.9, clamped: false),
        (requested: 10.0, expected: 40.0, clamped: true),
    ])
    func clampsRequestedTarget(requested: Double, expected: Double, clamped: Bool) {
        let result = SafetyLimits.clampTarget(requested)
        #expect(result.target == expected)
        #expect(result.wasClamped == clamped)
    }
}
