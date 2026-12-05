import Dispatch
import Foundation
import SaharaCore
import os

/// Minimal terminal output helpers; colour and in-place redraw only on a TTY.
struct Terminal {
    let isInteractive = isatty(STDOUT_FILENO) != 0

    func line(_ text: String) {
        print(text)
        fflush(stdout)
    }

    func warn(_ text: String) {
        FileHandle.standardError.write(Data("⚠️  \(text)\n".utf8))
    }

    func error(_ text: String) {
        FileHandle.standardError.write(Data("⛔️ \(text)\n".utf8))
    }

    func paint(_ text: String, _ code: Int) -> String {
        isInteractive ? "\u{1B}[\(code)m\(text)\u{1B}[0m" : text
    }
}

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

enum Format {
    static func celsius(_ value: Double) -> String {
        String(format: "%.1f °C", value)
    }

    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let (h, m, s) = (total / 3600, (total % 3600) / 60, total % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    static func summary(_ summary: SessionSummary) -> String {
        let headline: String
        switch summary.outcome {
        case .completed: headline = "☀️  All done — enjoy the warmth."
        case .interrupted: headline = "👋 Stopped. Stay warm!"
        case .aborted(let reason): headline = "🛑 Stopped for safety: \(reason)"
        }
        var lines = [headline]
        var detail = "   Ran \(clock(summary.elapsed)), average effort \(Int((summary.averageDuty * 100).rounded()))%"
        if let start = summary.startCelsius, let end = summary.endCelsius, let peak = summary.peakCelsius {
            detail += "; CPU \(celsius(start)) → \(celsius(end)) (peak \(celsius(peak)))"
        }
        lines.append(detail + ".")
        return lines.joined(separator: "\n")
    }
}
