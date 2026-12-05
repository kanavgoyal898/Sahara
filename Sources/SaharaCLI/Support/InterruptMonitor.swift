import Foundation
import os

/// Turns SIGINT/SIGTERM into a flag the session polls, so shutdown always
/// goes through the session's cleanup path.
final class InterruptMonitor: @unchecked Sendable {
    private let flag = OSAllocatedUnfairLock(initialState: false)
    private var sources: [any DispatchSourceSignal] = []

    init() {
        for sig in [SIGINT, SIGTERM, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .global())
            source.setEventHandler { [flag] in
                let alreadyTriggered = flag.withLock { triggered in
                    defer { triggered = true }
                    return triggered
                }
                // A second Ctrl-C while shutting down exits immediately.
                // Workers are separate threads in this process, so they die with it.
                if alreadyTriggered { _exit(130) }
            }
            source.resume()
            sources.append(source)
        }
    }

    var isTriggered: Bool { flag.withLock { $0 } }
}
