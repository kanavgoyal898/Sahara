/// Everything the safety policy looks at on each tick.
public struct Readings: Sendable, Equatable {
    public var cpuCelsius: Double?
    public var batteryCelsius: Double?
    public var thermalLevel: ThermalLevel
    public var isLowPowerModeEnabled: Bool
    public var power: PowerStatus
    /// Consecutive ticks on which the temperature source threw.
    public var consecutiveSensorFailures: Int

    public init(
        cpuCelsius: Double?,
        batteryCelsius: Double?,
        thermalLevel: ThermalLevel,
        isLowPowerModeEnabled: Bool,
        power: PowerStatus,
        consecutiveSensorFailures: Int = 0
    ) {
        self.cpuCelsius = cpuCelsius
        self.batteryCelsius = batteryCelsius
        self.thermalLevel = thermalLevel
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.power = power
        self.consecutiveSensorFailures = consecutiveSensorFailures
    }
}

/// Safety thresholds. The defaults are deliberately conservative; the hard
/// constants (`targetCeiling`, `cpuAbortCelsius`, `batteryAbortCelsius`) are not
/// exposed to users.
public struct SafetyLimits: Sendable, Equatable {
    /// Highest CPU die temperature a user may request.
    public static let targetCeiling: Double = 85
    /// Lowest CPU die temperature a user may request.
    public static let targetFloor: Double = 40

    /// Stop immediately if any CPU die sensor reaches this.
    public var cpuAbortCelsius: Double = 95
    /// Stop immediately if the battery reaches this (lithium-ion comfort limit).
    public var batteryAbortCelsius: Double = 40
    /// Refuse to run on battery below this charge.
    public var minimumBatteryPercent: Int = 30
    /// Running on battery at all requires explicit opt-in.
    public var allowBattery: Bool = false
    /// Running while Low Power Mode is on requires explicit opt-in.
    public var allowLowPowerMode: Bool = false
    /// Duty cap when macOS reports `.fair` thermal pressure.
    public var fairDutyCap: Double = 0.3
    /// Duty cap when no CPU temperature is available (thermal-state-only mode).
    public var sensorlessDutyCap: Double = 0.4
    /// Stop after this many consecutive sensor failures.
    public var maxConsecutiveSensorFailures: Int = 3

    public init(allowBattery: Bool = false, allowLowPowerMode: Bool = false) {
        self.allowBattery = allowBattery
        self.allowLowPowerMode = allowLowPowerMode
    }

    /// Clamps a requested target into the permitted range.
    public static func clampTarget(_ requested: Double) -> (target: Double, wasClamped: Bool) {
        let clamped = min(max(requested, targetFloor), targetCeiling)
        return (clamped, clamped != requested)
    }
}

public enum AbortReason: Sendable, Equatable, CustomStringConvertible {
    case lowPowerMode
    case onBattery
    case lowBattery(percent: Int)
    case thermalPressure(ThermalLevel)
    case cpuTooHot(celsius: Double)
    case batteryTooHot(celsius: Double)
    case sensorFailure

    public var description: String {
        switch self {
        case .lowPowerMode:
            "Low Power Mode is on. Turn it off, or pass --allow-low-power."
        case .onBattery:
            "Running on battery. Plug in, or pass --allow-battery."
        case .lowBattery(let percent):
            "Battery is at \(percent)% — too low to spend on heat."
        case .thermalPressure(let level):
            "macOS reports \(level) thermal pressure."
        case .cpuTooHot(let celsius):
            "CPU reached \(Self.format(celsius)) — emergency stop."
        case .batteryTooHot(let celsius):
            "Battery reached \(Self.format(celsius)) — protecting battery health."
        case .sensorFailure:
            "Temperature sensors stopped responding."
        }
    }

    private static func format(_ celsius: Double) -> String {
        "\((celsius * 10).rounded() / 10) °C"
    }
}

public enum SafetyDecision: Sendable, Equatable {
    /// Heating may continue with duty no higher than `maxDuty`.
    case proceed(maxDuty: Double, warning: String?)
    /// Heating must stop now.
    case abort(AbortReason)
}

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
