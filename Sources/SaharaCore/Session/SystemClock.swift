import Foundation

/// Keeps counting while the Mac sleeps, so a session interrupted by closing the
/// lid is over at its usual time instead of resuming hours later.
public struct SystemClock: SessionClock {
    public init() {}

    public func now() -> TimeInterval {
        Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
    }

    public func sleep(_ seconds: TimeInterval) {
        guard seconds > 0 else { return }
        Thread.sleep(forTimeInterval: seconds)
    }
}
