import Foundation
import os

@testable import SaharaCore

/// Records launchd calls instead of making them; can be told to fail loads.
final class RecordingServices: ServiceManager, @unchecked Sendable {
    struct Log { var attempts = 0; var loaded: [String] = []; var unloaded: [String] = [] }
    private let log = OSAllocatedUnfairLock(initialState: Log())
    /// Which load attempts fail, counting from 1.
    let failingAttempts: ClosedRange<Int>?

    init(failLoads: Bool = false) {
        failingAttempts = failLoads ? 1...Int.max : nil
    }

    init(failingAttempts: ClosedRange<Int>) {
        self.failingAttempts = failingAttempts
    }

    func load(plistAt url: URL) throws(ScheduleError) {
        let attempt = log.withLock { s -> Int in
            s.attempts += 1
            return s.attempts
        }
        if failingAttempts?.contains(attempt) == true {
            throw .launchctlFailed("Bootstrap failed: 5: Input/output error")
        }
        log.withLock { $0.loaded.append(url.lastPathComponent) }
    }

    func unload(label: String) {
        log.withLock { $0.unloaded.append(label) }
    }

    var snapshot: Log { log.withLock { $0 } }
}
