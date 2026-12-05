import Foundation

public struct SessionSummary: Sendable {
    public let outcome: SessionOutcome
    public let elapsed: TimeInterval
    public let startCelsius: Double?
    public let peakCelsius: Double?
    public let endCelsius: Double?
    public let averageDuty: Double
}
