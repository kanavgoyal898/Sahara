import Testing

@testable import SaharaCore

@Suite("Fan governor")
struct FanGovernorTests {
    @Test func noCapWhileTheFansAreCalm() {
        var governor = FanGovernor()
        for _ in 0..<600 { _ = governor.update(fanLoad: 0.1, dt: 1) }
        #expect(governor.cap == 1)
        #expect(!governor.isLimiting)
    }

    @Test func capFallsMoreTheFurtherTheFansAreOver() {
        func cap(_ load: Double) -> Double {
            var governor = FanGovernor()
            return governor.update(fanLoad: load, dt: 1)
        }
        #expect(cap(0.5) < 1)
        #expect(cap(0.7) < cap(0.5))
        #expect(cap(0.95) < cap(0.7))
    }

    @Test func busyFansKeepLoweringTheCapButNeverBelowTheMinimum() {
        var governor = FanGovernor()
        let first = governor.update(fanLoad: 0.9, dt: 1)
        let later = (0..<60).map { _ in governor.update(fanLoad: 0.9, dt: 1) }.last!
        #expect(later < first)
        for _ in 0..<10_000 { _ = governor.update(fanLoad: 1, dt: 1) }
        #expect(governor.cap == governor.minimumCap)
        #expect(governor.isLimiting)
    }

    @Test func capComesBackGraduallyAsTheFansSettle() {
        var governor = FanGovernor()
        for _ in 0..<120 { _ = governor.update(fanLoad: 0.9, dt: 1) }
        let low = governor.cap
        let next = governor.update(fanLoad: 0.4, dt: 1)
        #expect(next > low)
        #expect(next < 1)  // No jump straight back to full effort.
    }

    @Test func holdsWithoutAFanReading() {
        var governor = FanGovernor()
        _ = governor.update(fanLoad: 0.9, dt: 1)
        let cap = governor.cap
        #expect(governor.update(fanLoad: nil, dt: 100) == cap)
    }

    /// A first-order fan model with dead time, sized from a live M3 Pro run:
    /// full effort drives the fans to 95% load, they start reacting after 20 s
    /// and settle with a 75 s time constant. The governor should settle near
    /// 45% without swinging back and forth across it.
    @Test func settlesNearTheTargetWithoutSwinging() {
        var governor = FanGovernor()
        var fanLoad = 0.0
        var history = [Double](repeating: 1, count: 20)  // Effort, 1 s per entry.
        var loads: [Double] = []
        for _ in 0..<1_800 {
            let cap = governor.update(fanLoad: fanLoad, dt: 1)
            history.append(cap)
            let delayed = history.removeFirst()
            fanLoad += (0.95 * delayed - fanLoad) / 75
            loads.append(fanLoad)
        }
        let lastTenMinutes = loads.suffix(600)
        #expect(abs(lastTenMinutes.last! - 0.45) < 0.03)
        #expect(lastTenMinutes.max()! - lastTenMinutes.min()! < 0.05)
        #expect(loads.max()! < 0.75)  // A modest overshoot on the way in.
    }
}
