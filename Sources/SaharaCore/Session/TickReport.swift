import Foundation

/// One control-loop iteration, for display.
public struct TickReport: Sendable {
    public let elapsed: TimeInterval
    public let remaining: TimeInterval
    /// Total configured session length.
    public let duration: TimeInterval
    public let target: Double
    public let readings: Readings
    public let duty: Double
    public let maxDuty: Double
    public let isPaused: Bool
    public let warning: String?

    public init(
        elapsed: TimeInterval,
        remaining: TimeInterval,
        duration: TimeInterval,
        target: Double,
        readings: Readings,
        duty: Double,
        maxDuty: Double,
        isPaused: Bool,
        warning: String?
    ) {
        self.elapsed = elapsed
        self.remaining = remaining
        self.duration = duration
        self.target = target
        self.readings = readings
        self.duty = duty
        self.maxDuty = maxDuty
        self.isPaused = isPaused
        self.warning = warning
    }
}
