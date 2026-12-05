import Foundation
import os

@testable import SaharaCore

/// Clock that advances instantly when asked to sleep.
final class FakeClock: SessionClock, @unchecked Sendable {
    private let time = OSAllocatedUnfairLock(initialState: 0.0)
    func now() -> TimeInterval { time.withLock { $0 } }
    func sleep(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
}
