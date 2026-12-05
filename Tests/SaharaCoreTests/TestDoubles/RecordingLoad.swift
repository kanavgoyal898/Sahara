import os

@testable import SaharaCore

/// Records what the session asked of the load generator.
final class RecordingLoad: LoadSink, @unchecked Sendable {
    struct Log { var started = false; var stopped = false; var duties: [Double] = [] }
    private let log = OSAllocatedUnfairLock(initialState: Log())

    func start() { log.withLock { $0.started = true } }
    func setDuty(_ duty: Double) { log.withLock { $0.duties.append(duty) } }
    func stop() { log.withLock { $0.stopped = true } }

    var snapshot: Log { log.withLock { $0 } }
}
