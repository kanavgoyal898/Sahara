import Foundation
import SaharaCore

/// Full-screen live view of a running session.
///
/// Redraws on every tick and immediately after each key press. Called from
/// both the session thread and the key thread, so all state sits behind a lock.
final class Dashboard: @unchecked Sendable {
    static let historyLength = 60

    private let terminal: Terminal
    private let control: SessionControl
    private let workers: Int
    private let lock = NSLock()

    private var report: TickReport?
    private var history: [Double] = []
    private var message: (text: String, expires: Date)?
    private var isClosed = false

    init(terminal: Terminal, control: SessionControl, workers: Int) {
        self.terminal = terminal
        self.control = control
        self.workers = workers
    }

    func update(_ report: TickReport) {
        lock.withLock {
            self.report = report
            if let cpu = report.readings.cpuCelsius {
                history.append(cpu)
                if history.count > Self.historyLength { history.removeFirst() }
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

    /// Stops all further drawing. Call before leaving the alternate screen.
    func close() {
        lock.withLock { isClosed = true }
    }

    // MARK: - Drawing (caller holds the lock)

    private func draw() {
        guard !isClosed else { return }
        Screen.write(
            Screen.home + frame().map { $0 + Screen.clearToEndOfLine }.joined(separator: "\n")
                + Screen.clearToEndOfScreen)
    }

    private func frame() -> [String] {
        let target = control.targetCelsius
        let paused = control.isPaused
        let stopping = control.isStopRequested
        let state =
            stopping
            ? terminal.paint("stopping", 2) : paused ? terminal.paint("PAUSED", 33) : terminal.paint("running", 32)

        var lines = [
            terminal.paint("Sahara", 1) + "  " + Self.label(forTarget: target) + "    " + state,
            "",
        ]

        guard let report else {
            lines.append("  Reading sensors...")
            lines.append(contentsOf: footer())
            return lines
        }

        let cpu = report.readings.cpuCelsius.map { colouredTemperature($0, target: target) } ?? "n/a"
        lines.append(row("CPU", "\(cpu)    target \(terminal.paint(Format.celsius(target), 1))"))
        lines.append(row("History", Sparkline.render(history, width: Self.historyLength) + "  last minute"))

        let percent = Int((report.duty * 100).rounded())
        var effort = gauge(report.duty, width: 30) + " \(Format.padded(percent, width: 3))%"
        if report.maxDuty < 1 {
            effort += "    limited to \(Int((report.maxDuty * 100).rounded()))%"
        }
        lines.append(row("Effort", effort + "    \(Format.cores(workers))"))

        let battery = report.readings.batteryCelsius.map(Format.celsius) ?? "n/a"
        lines.append(row("Battery", "\(battery)    \(Format.power(report.readings.power))"))
        lines.append(row("Thermal", thermal(report.readings.thermalLevel)))
        lines.append(
            row("Time", "\(Format.clock(report.remaining)) left of \(Format.clock(report.duration))"))
        lines.append("")

        if let warning = report.warning {
            lines.append("  " + terminal.paint("note: " + warning, 33))
        } else if let message, message.expires > Date() {
            lines.append("  " + terminal.paint(message.text, 36))
        } else {
            lines.append("")
        }
        lines.append(contentsOf: footer())
        return lines
    }

    private func footer() -> [String] {
        let keys = [
            ("↑/↓", "target"), ("1", "cozy"), ("2", "warm"), ("3", "toasty"), ("p", "pause"), ("q", "quit"),
        ]
        return ["", "  " + keys.map { terminal.paint($0.0, 1) + " " + $0.1 }.joined(separator: "   ")]
    }

    private func row(_ title: String, _ value: String) -> String {
        "  " + terminal.paint(title.padding(toLength: 10, withPad: " ", startingAt: 0), 2) + value
    }

    private func gauge(_ fraction: Double, width: Int) -> String {
        let filled = Int((min(max(fraction, 0), 1) * Double(width)).rounded())
        let body = String(repeating: "█", count: filled) + String(repeating: "░", count: width - filled)
        return "▕" + terminal.paint(body, 33) + "▏"
    }

    private func colouredTemperature(_ celsius: Double, target: Double) -> String {
        let code = celsius < target - 5 ? 36 : (celsius <= target + 2 ? 33 : 31)
        return terminal.paint(Format.celsius(celsius), code)
    }

    private func thermal(_ level: ThermalLevel) -> String {
        switch level {
        case .nominal: terminal.paint("nominal", 32)
        case .fair: terminal.paint("fair", 33)
        case .serious, .critical: terminal.paint(level.description, 31)
        }
    }

    /// The preset name whose target matches, or "custom".
    static func label(forTarget target: Double) -> String {
        Preset.allCases.first { $0.targetCelsius == target }?.rawValue ?? "custom"
    }
}
