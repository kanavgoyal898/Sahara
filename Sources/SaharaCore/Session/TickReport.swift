import Foundation

/// One control-loop iteration, for display.
public struct TickReport: Sendable {
    public let mode: HeatMode
    public let elapsed: TimeInterval
    public let remaining: TimeInterval
    /// Total configured session length.
    public let duration: TimeInterval
    /// Target for `mode`.
    public let target: Double
    /// CPU temperature the inner loop is steering toward: the target itself in
    /// cpu mode, or the chassis loop's current aim in chassis mode.
    public let aimCelsius: Double
    public let readings: Readings
    public let duty: Double
    /// Highest effort allowed this tick: the safety policy's limit, lowered
    /// further by the fan governor in chassis mode.
    public let maxDuty: Double
    public let isPaused: Bool
    public let warning: String?

    public init(
        mode: HeatMode = .cpu,
        elapsed: TimeInterval,
        remaining: TimeInterval,
        duration: TimeInterval,
        target: Double,
        aimCelsius: Double? = nil,
        readings: Readings,
        duty: Double,
        maxDuty: Double,
        isPaused: Bool,
        warning: String?
    ) {
        self.mode = mode
        self.elapsed = elapsed
        self.remaining = remaining
        self.duration = duration
        self.target = target
        self.aimCelsius = aimCelsius ?? target
        self.readings = readings
        self.duty = duty
        self.maxDuty = maxDuty
        self.isPaused = isPaused
        self.warning = warning
    }
}
