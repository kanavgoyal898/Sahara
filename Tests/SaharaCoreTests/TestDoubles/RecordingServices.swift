import Foundation
import os

@testable import SaharaCore

/// Records launchd calls instead of making them; can be told to fail loads.
final class RecordingServices: ServiceManager, @unchecked Sendable {
    struct Log { var loaded: [String] = []; var unloaded: [String] = [] }
    private let log = OSAllocatedUnfairLock(initialState: Log())
    let failLoads: Bool

    init(failLoads: Bool = false) {
        self.failLoads = failLoads
    }

    func load(plistAt url: URL) throws(ScheduleError) {
        if failLoads { throw .launchctlFailed("Bootstrap failed: 5: Input/output error") }
        log.withLock { $0.loaded.append(url.lastPathComponent) }
    }

    func unload(label: String) {
        log.withLock { $0.unloaded.append(label) }
    }

    var snapshot: Log { log.withLock { $0 } }
}
