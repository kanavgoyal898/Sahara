import Foundation

public struct SessionSummary: Sendable {
    public let mode: HeatMode
    public let outcome: SessionOutcome
    public let elapsed: TimeInterval
    /// CPU die temperatures.
    public let startCelsius: Double?
    public let peakCelsius: Double?
    public let endCelsius: Double?
    /// Chassis (battery) temperatures.
    public let startChassisCelsius: Double?
    public let endChassisCelsius: Double?
    public let averageDuty: Double
}
