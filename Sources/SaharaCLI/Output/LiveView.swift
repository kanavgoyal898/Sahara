import Foundation
import SaharaCore

/// Renders session progress: a single in-place status line on a TTY,
/// one line every few seconds otherwise (e.g. when piped to a log).
final class LiveView {
    private let terminal: Terminal
    private let label: String
    private var lastWarning: String?
    private var ticks = 0

    init(terminal: Terminal, label: String) {
        self.terminal = terminal
        self.label = label
    }

    func render(_ report: TickReport) {
        defer { ticks += 1 }

        if let warning = report.warning, warning != lastWarning {
            if terminal.isInteractive { print("\r\u{1B}[2K", terminator: "") }
            terminal.warn(warning)
        }
        lastWarning = report.warning

        let line = compose(report)
        if terminal.isInteractive {
            print("\r\u{1B}[2K" + line, terminator: "")
            fflush(stdout)
        } else if ticks % 5 == 0 {
            terminal.line(line)
        }
    }

    func finish() {
        if terminal.isInteractive && ticks > 0 { print("") }
    }

    private func compose(_ report: TickReport) -> String {
        let colour = colouredTemperature(target: report.target)
        let readings = report.readings
        let percent = Int((report.duty * 100).rounded())
        let effort = "\(bar(report.duty)) \(Format.padded(percent, width: 3))%"
        let tail = "  \(Format.clock(report.remaining)) left  [\(readings.thermalLevel)]"

        switch report.mode {
        case .chassis:
            let chassis = readings.batteryCelsius.map(colour) ?? "chassis n/a"
            let cpu = readings.cpuCelsius.map { "  CPU \(Format.celsius($0))" } ?? ""
            let fans = readings.fans?.fastestRPM.map { $0 > 0 ? "  fans \(Int($0.rounded())) rpm" : "  fans off" } ?? ""
            return "\(label)  chassis \(chassis) → \(Format.celsius(report.target))  \(effort)\(cpu)\(fans)\(tail)"
        case .cpu:
            let cpu = readings.cpuCelsius.map(colour) ?? "CPU n/a"
            let battery = readings.batteryCelsius.map { "  battery \(Format.celsius($0))" } ?? ""
            return "\(label)  \(cpu) → \(Format.celsius(report.target))  \(effort)\(battery)\(tail)"
        }
    }

    private func colouredTemperature(target: Double) -> (Double) -> String {
        { celsius in
            let text = Format.celsius(celsius)
            let code = celsius < target - 5 ? 36 : (celsius <= target + 2 ? 33 : 31)  // cyan / yellow / red
            return self.terminal.paint(text, code)
        }
    }

    private func bar(_ duty: Double, width: Int = 12) -> String {
        let filled = Int((duty * Double(width)).rounded())
        let body = String(repeating: "█", count: filled) + String(repeating: "░", count: width - filled)
        return "▕" + terminal.paint(body, 33) + "▏"
    }
}
