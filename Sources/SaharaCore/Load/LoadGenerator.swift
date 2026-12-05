import Foundation
import os

/// Something that turns a duty cycle into heat.
public protocol LoadSink: AnyObject, Sendable {
    func start()
    /// Sets the duty cycle (`0...1`) and refreshes the watchdog heartbeat.
    func setDuty(_ duty: Double)
    /// Stops all work and waits for workers to exit.
    func stop()
}

/// Generates CPU heat with duty-cycled busy loops on background threads.
///
/// Each worker alternates between spinning for `duty × period` and sleeping
/// for the remainder. Workers run at utility QoS so interactive work wins,
/// and they exit on their own if the controller's heartbeat goes stale —
/// a hung control loop can never leave the CPU pinned.
public final class LoadGenerator: LoadSink, @unchecked Sendable {
    public let workerCount: Int
    public let period: TimeInterval
    public let heartbeatTimeout: TimeInterval

    private struct State {
        var duty: Double = 0
        var running = false
        var lastHeartbeat: UInt64 = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let group = DispatchGroup()

    public init(workerCount: Int, period: TimeInterval = 0.1, heartbeatTimeout: TimeInterval = 3) {
        precondition(workerCount > 0, "workerCount must be positive")
        self.workerCount = workerCount
        self.period = period
        self.heartbeatTimeout = heartbeatTimeout
    }

    deinit { stop() }

    /// Recommended worker count: leave two cores free for the user.
    public static var defaultWorkerCount: Int {
        max(1, ProcessInfo.processInfo.activeProcessorCount - 2)
    }

    public func start() {
        let alreadyRunning = state.withLock { s -> Bool in
            if s.running { return true }
            s.running = true
            s.duty = 0
            s.lastHeartbeat = DispatchTime.now().uptimeNanoseconds
            return false
        }
        guard !alreadyRunning else { return }

        for index in 0..<workerCount {
            group.enter()
            let thread = Thread { [self] in
                defer { group.leave() }
                work()
            }
            thread.name = "sahara.worker.\(index)"
            thread.qualityOfService = .utility
            thread.start()
        }
    }

    public func setDuty(_ duty: Double) {
        let clamped = duty.isFinite ? min(max(duty, 0), 1) : 0
        state.withLock {
            $0.duty = clamped
            $0.lastHeartbeat = DispatchTime.now().uptimeNanoseconds
        }
    }

    public func stop() {
        state.withLock {
            $0.running = false
            $0.duty = 0
        }
        // Workers notice within one period.
        _ = group.wait(timeout: .now() + period * 5)
    }

    public var isRunning: Bool { state.withLock { $0.running } }

    private func work() {
        let periodNanos = UInt64(period * 1_000_000_000)
        let timeoutNanos = UInt64(heartbeatTimeout * 1_000_000_000)
        var sink = 1.000_001

        while true {
            let (duty, running, heartbeat) = state.withLock { ($0.duty, $0.running, $0.lastHeartbeat) }
            guard running else { break }

            let cycleStart = DispatchTime.now().uptimeNanoseconds
            if cycleStart &- heartbeat > timeoutNanos {
                // Watchdog: the controller stopped talking to us. Stand down.
                state.withLock { $0.running = false; $0.duty = 0 }
                break
            }

            let busyUntil = cycleStart + UInt64(Double(periodNanos) * duty)
            while DispatchTime.now().uptimeNanoseconds < busyUntil {
                for _ in 0..<2_000 { sink = sink * 0.999_999_9 + 1e-7 }
            }

            let elapsed = DispatchTime.now().uptimeNanoseconds &- cycleStart
            if elapsed < periodNanos {
                Thread.sleep(forTimeInterval: Double(periodNanos - elapsed) / 1_000_000_000)
            }
        }
        blackHole(sink)
    }
}

/// Keeps a value observable so the optimiser cannot delete the busy loop.
@inline(never)
private func blackHole(_ value: Double) {
    if value.isNaN { FileHandle.standardError.write(Data("\(value)".utf8)) }
}
