import Foundation

public struct SessionConfig: Sendable {
    public var targetCelsius: Double
    public var duration: TimeInterval
    public var limits: SafetyLimits
    /// Seconds between control updates.
    public var tickInterval: TimeInterval

    public init(
        targetCelsius: Double,
        duration: TimeInterval = SessionDuration.default,
        limits: SafetyLimits = SafetyLimits(),
        tickInterval: TimeInterval = 1
    ) {
        self.targetCelsius = SafetyLimits.clampTarget(targetCelsius).target
        self.duration = min(max(duration, 0), SessionDuration.maximum)
        self.limits = limits
        self.tickInterval = tickInterval
    }
}
