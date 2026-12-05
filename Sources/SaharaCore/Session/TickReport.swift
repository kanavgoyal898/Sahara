import Foundation

/// One control-loop iteration, for display.
public struct TickReport: Sendable {
    public let elapsed: TimeInterval
    public let remaining: TimeInterval
    public let target: Double
    public let readings: Readings
    public let duty: Double
    public let maxDuty: Double
    public let warning: String?
}
