import Foundation
import SaharaCore

/// Full-screen live view of a running session.
///
/// Holds the latest session state and redraws on every tick and after each
/// key press. Layout lives in `DashboardRenderer`. Called from both the
/// session thread and the key thread, so all state sits behind a lock.
final class Dashboard: @unchecked Sendable {
    /// Enough samples to fill the widest graph.
    static let historyCapacity = DashboardRenderer.maximumBoxWidth

    private let terminal: Terminal
    private let control: SessionControl
    private let hardware: @Sendable () -> String
    private let lock = NSLock()

    private var report: TickReport?
    private var history: [Double] = []
    private var message: (text: String, expires: Date)?
    private var lastSize: TerminalSize?
    private var isClosed = false

    /// - Parameter hardware: What's heating, such as "11 cores + GPU". Re-read
    ///   on every redraw, so a GPU that stops shows up.
    init(terminal: Terminal, control: SessionControl, hardware: @escaping @Sendable () -> String) {
        self.terminal = terminal
        self.control = control
        self.hardware = hardware
    }

    func update(_ report: TickReport) {
        lock.withLock {
            self.report = report
            // Graph the temperature this mode steers by.
            if let celsius = report.mode.controlledCelsius(report.readings) {
                history.append(celsius)
                if history.count > Self.historyCapacity { history.removeFirst() }
            }
            draw()
        }
    }

    /// Shows a short-lived status message and redraws.
    func flash(_ text: String, seconds: TimeInterval = 3) {
        lock.withLock {
            message = (text, Date().addingTimeInterval(seconds))
            draw()
        }
    }

    /// Redraws with the current state, for example after a resize.
    func redraw() {
        lock.withLock { draw() }
    }

    /// Stops all further drawing. Call before leaving the alternate screen.
    func close() {
        lock.withLock { isClosed = true }
    }

    /// The preset name whose target for `mode` matches, or "custom".
    static func label(forTarget target: Double, mode: HeatMode) -> String {
        Preset.matching(target, mode: mode)?.rawValue ?? "custom"
    }

    // MARK: - Drawing (caller holds the lock)

    private func draw() {
        guard !isClosed else { return }
        let size = TerminalSize.current()
        // After a resize, wrapped remnants of the old frame can linger: clear fully.
        let clear = size != lastSize ? "\u{1B}[2J" : ""
        lastSize = size

        let snapshot = DashboardSnapshot(
            mode: control.mode,
            target: control.targetCelsius,
            isPaused: control.isPaused,
            isStopping: control.isStopRequested,
            hardware: hardware(),
            report: report,
            history: history,
            message: message.flatMap { $0.expires > Date() ? $0.text : nil }
        )
        let lines = DashboardRenderer.render(snapshot, size: size, terminal: terminal)
        Screen.write(
            clear + Screen.home + lines.map { $0 + Screen.clearToEndOfLine }.joined(separator: "\r\n")
                + Screen.clearToEndOfScreen)
    }
}
