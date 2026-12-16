import os

@testable import SaharaCore

/// Records what the session asked of the load generator. Can play a load that
/// has failed, or one whose watchdog trips after a number of duty changes.
final class RecordingLoad: LoadSink, @unchecked Sendable {
    struct Log {
        var started = false; var stopped = false; var duties: [Double] = []; var starts = 0; var running = false
    }
    private let log = OSAllocatedUnfairLock(initialState: Log())
    let hasFailed: Bool
    let tripsAfter: Int?

    init(hasFailed: Bool = false, tripsAfter: Int? = nil) {
        self.hasFailed = hasFailed
        self.tripsAfter = tripsAfter
    }

    func start() {
        log.withLock {
            $0.started = true; $0.starts += 1; $0.running = !hasFailed
        }
    }
    func setDuty(_ duty: Double) {
        log.withLock {
            $0.duties.append(duty)
            if $0.duties.count == tripsAfter { $0.running = false }
        }
    }
    func stop() {
        log.withLock {
            $0.stopped = true; $0.running = false
        }
    }
    var isRunning: Bool { log.withLock { $0.running } }

    var snapshot: Log { log.withLock { $0 } }
}
