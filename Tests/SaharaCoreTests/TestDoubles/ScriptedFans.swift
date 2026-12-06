import os

@testable import SaharaCore

/// Replays a script of fan loads (one fan, 2000–6000 RPM); repeats the last one.
final class ScriptedFans: FanSource, @unchecked Sendable {
    private let loads: OSAllocatedUnfairLock<[Double]>

    init(loads: [Double]) {
        self.loads = OSAllocatedUnfairLock(initialState: loads)
    }

    func read() -> FanStatus? {
        let load = loads.withLock { s in s.count > 1 ? s.removeFirst() : s[0] }
        return FanStatus(fans: [FanReading(actual: 2000 + load * 4000, minimum: 2000, maximum: 6000)])
    }
}
