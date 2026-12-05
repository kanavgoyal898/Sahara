import Foundation

/// Monotonic time source, injectable for tests.
public protocol SessionClock: Sendable {
    /// Seconds on a monotonic timeline.
    func now() -> TimeInterval
    func sleep(_ seconds: TimeInterval)
}
