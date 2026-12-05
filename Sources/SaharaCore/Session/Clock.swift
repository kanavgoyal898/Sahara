import Foundation

/// Monotonic time source, injectable for tests.
public protocol SessionClock: Sendable {
    /// Seconds on a monotonic timeline.
    func now() -> TimeInterval
    func sleep(_ seconds: TimeInterval)
}

public struct SystemClock: SessionClock {
    public init() {}

    public func now() -> TimeInterval {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
    }

    public func sleep(_ seconds: TimeInterval) {
        guard seconds > 0 else { return }
        Thread.sleep(forTimeInterval: seconds)
    }
}
