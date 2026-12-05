import Foundation
import os

/// Reads key presses on a background thread and forwards them to a handler.
///
/// The thread blocks in `read(2)`; once stopped, any further keys are
/// ignored and the thread ends with the process.
final class KeyReader: Sendable {
    private let isStopped = OSAllocatedUnfairLock(initialState: false)

    init(handler: @escaping @Sendable (Key) -> Void) {
        let thread = Thread { [isStopped] in
            while !isStopped.withLock({ $0 }) {
                let keys = RawTerminal.readKeys()
                if keys.isEmpty { return }  // EOF or error.
                for key in keys where !isStopped.withLock({ $0 }) {
                    handler(key)
                }
            }
        }
        thread.name = "sahara.keys"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func stop() {
        isStopped.withLock { $0 = true }
    }
}
