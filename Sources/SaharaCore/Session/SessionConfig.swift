import Foundation

public struct SessionConfig: Sendable {
    public var mode: HeatMode
    /// Target for `mode`: battery temperature in chassis mode, CPU die in cpu mode.
    public var targetCelsius: Double
    public var duration: TimeInterval
    public var limits: SafetyLimits
    /// Seconds between control updates.
    public var tickInterval: TimeInterval
    /// Chassis mode backs off once the fans pass this fraction of their range.
    public var fanLoadThreshold: Double

    public init(
        mode: HeatMode = .cpu,
        targetCelsius: Double,
        duration: TimeInterval? = nil,
        limits: SafetyLimits = SafetyLimits(),
        tickInterval: TimeInterval = 1,
        fanLoadThreshold: Double = ChassisController.defaultFanLoadThreshold
    ) {
        self.mode = mode
        self.targetCelsius = SafetyLimits.clampTarget(targetCelsius, for: mode).target
        self.duration = min(max(duration ?? mode.defaultDuration, 0), SessionDuration.maximum)
        self.limits = limits
        self.tickInterval = tickInterval
        self.fanLoadThreshold = min(max(fanLoadThreshold, 0), 1)
    }
}
