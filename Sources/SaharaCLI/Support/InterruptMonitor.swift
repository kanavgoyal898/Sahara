import Foundation
import os

/// Routes SIGINT, SIGTERM and SIGHUP into a stop request so shutdown always
/// goes through the session's cleanup path.
///
/// A second signal while shutting down exits immediately, after running
/// `beforeForceExit` (used to restore the terminal). Workers are threads in
/// this process, so they end with it.
final class InterruptMonitor: @unchecked Sendable {
    private let count = OSAllocatedUnfairLock(initialState: 0)
    private var sources: [any DispatchSourceSignal] = []

    init(
        onInterrupt: @escaping @Sendable () -> Void,
        beforeForceExit: @escaping @Sendable () -> Void = {}
    ) {
        for sig in [SIGINT, SIGTERM, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .global())
            source.setEventHandler { [count] in
                let previous = count.withLock { value in
                    defer { value += 1 }
                    return value
                }
                if previous == 0 {
                    onInterrupt()
                } else {
                    beforeForceExit()
                    _exit(130)
                }
            }
            source.resume()
            sources.append(source)
        }
    }

    deinit {
        sources.forEach { $0.cancel() }
        for sig in [SIGINT, SIGTERM, SIGHUP] {
            signal(sig, SIG_DFL)
        }
    }
}
