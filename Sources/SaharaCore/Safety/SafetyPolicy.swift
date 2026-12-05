/// Pure, stateless safety rules. Evaluated before starting and on every tick.
public struct SafetyPolicy: Sendable {
    public let limits: SafetyLimits

    public init(limits: SafetyLimits = SafetyLimits()) {
        self.limits = limits
    }

    public func evaluate(_ r: Readings) -> SafetyDecision {
        if r.isLowPowerModeEnabled && !limits.allowLowPowerMode {
            return .abort(.lowPowerMode)
        }
        if !r.power.isOnAC {
            guard limits.allowBattery else { return .abort(.onBattery) }
            // Unknown charge on battery is treated as too low.
            let percent = r.power.batteryPercent ?? 0
            if percent < limits.minimumBatteryPercent {
                return .abort(.lowBattery(percent: percent))
            }
        }
        if r.thermalLevel >= .serious {
            return .abort(.thermalPressure(r.thermalLevel))
        }
        if let cpu = r.cpuCelsius, cpu >= limits.cpuAbortCelsius {
            return .abort(.cpuTooHot(celsius: cpu))
        }
        if let battery = r.batteryCelsius, battery >= limits.batteryAbortCelsius {
            return .abort(.batteryTooHot(celsius: battery))
        }
        if r.consecutiveSensorFailures >= limits.maxConsecutiveSensorFailures {
            return .abort(.sensorFailure)
        }

        var maxDuty = 1.0
        var warnings: [String] = []
        if r.cpuCelsius == nil {
            maxDuty = min(maxDuty, limits.sensorlessDutyCap)
            warnings.append("no CPU temperature — limited to \(Int(limits.sensorlessDutyCap * 100))%")
        }
        if r.thermalLevel == .fair {
            maxDuty = min(maxDuty, limits.fairDutyCap)
            warnings.append("fair thermal pressure — limited to \(Int(limits.fairDutyCap * 100))%")
        }
        return .proceed(maxDuty: maxDuty, warning: warnings.isEmpty ? nil : warnings.joined(separator: "; "))
    }
}
