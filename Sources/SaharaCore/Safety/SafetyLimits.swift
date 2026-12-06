/// Safety thresholds. The defaults are deliberately conservative; the hard
/// constants (`targetCeiling`, `cpuAbortCelsius`, `batteryAbortCelsius`) are not
/// exposed to users.
public struct SafetyLimits: Sendable, Equatable {
    /// Highest CPU die temperature a user may request.
    public static let targetCeiling: Double = 85
    /// Lowest CPU die temperature a user may request.
    public static let targetFloor: Double = 40
    /// Highest chassis (battery) temperature a user may request; well below
    /// `batteryAbortCelsius` so normal control never trips the emergency stop.
    public static let chassisTargetCeiling: Double = 37
    /// Lowest chassis (battery) temperature a user may request.
    public static let chassisTargetFloor: Double = 30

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

    /// Clamps a requested target into the range permitted for `mode`.
    public static func clampTarget(_ requested: Double, for mode: HeatMode = .cpu) -> (
        target: Double, wasClamped: Bool
    ) {
        let range = mode.targetRange
        let clamped = min(max(requested, range.lowerBound), range.upperBound)
        return (clamped, clamped != requested)
    }
}
