import Foundation
import IOKit.pwr_mgt

/// Keeps an idle Mac from going to sleep until released, or until `timeout`.
///
/// The timeout matters when the process is suspended (Ctrl-Z): it can't release
/// anything then, and `ProcessInfo.beginActivity` would keep the Mac awake for
/// as long as the job stayed suspended.
final class SleepBlocker {
    private var assertion = IOPMAssertionID(kIOPMNullAssertionID)

    init(reason: String, timeout: TimeInterval) {
        // If this fails, the session still runs: the Mac may just fall asleep.
        _ = IOPMAssertionCreateWithDescription(
            kIOPMAssertPreventUserIdleSystemSleep as CFString, reason as CFString, nil, nil, nil, timeout,
            kIOPMAssertionTimeoutActionRelease as CFString, &assertion)
    }

    deinit { IOPMAssertionRelease(assertion) }
}
