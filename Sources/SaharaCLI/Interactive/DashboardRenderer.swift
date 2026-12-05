import SaharaCore

/// Everything the dashboard shows, captured at one moment.
struct DashboardSnapshot {
    var mode: HeatMode
    /// Target for `mode`: chassis (battery) or CPU temperature.
    var target: Double
    var isPaused: Bool
    var isStopping: Bool
    var workers: Int
    var report: TickReport?
    /// Temperatures of what `mode` steers by, oldest first, one per tick.
    var history: [Double]
    var message: String?
}

/// Lays out the dashboard as lines of text. Pure, so layout can be tested.
///
/// On terminals at least `minimumBoxWidth` wide it draws a bordered box whose
/// every line is exactly the same visible width (capped at `maximumBoxWidth`);
/// on narrower terminals it falls back to unbordered lines truncated to fit.
enum DashboardRenderer {
    static let minimumBoxWidth = 44
    static let maximumBoxWidth = 80
    static let leftLabelWidth = 11
    static let rightLabelWidth = 9

    static func render(_ snapshot: DashboardSnapshot, size: TerminalSize, terminal: Terminal) -> [String] {
        let renderer = Builder(snapshot: snapshot, terminal: terminal)
        var lines: [String]
        if size.columns >= minimumBoxWidth {
            lines = renderer.boxed(width: min(size.columns, maximumBoxWidth))
        } else {
            lines = renderer.compact(width: max(size.columns, 1))
        }
        if lines.count > size.rows {
            lines = Array(lines.prefix(max(size.rows, 1)))
        }
        return lines
    }

    // MARK: - Builder

    private struct Builder {
        let snapshot: DashboardSnapshot
        let terminal: Terminal

        private func dim(_ text: String) -> String { terminal.paint(text, 2) }
        private func bold(_ text: String) -> String { terminal.paint(text, 1) }

        // MARK: Boxed layout

        func boxed(width: Int) -> [String] {
            let inner = width - 4  // "│ " + content + " │"
            let targetText = bold(Format.celsius(snapshot.target))
            var body: [String] = [""]
            switch snapshot.mode {
            case .chassis: body.append(twoColumns(inner, "Chassis", chassisText, "Target", targetText))
            case .cpu: body.append(twoColumns(inner, "CPU", cpuText, "Target", targetText))
            }
            body.append(contentsOf: historyRows(inner))
            body.append("")
            body.append(effortRow(inner))
            body.append("")
            switch snapshot.mode {
            case .chassis: body.append(twoColumns(inner, "CPU", cpuText, "CPU aim", aimText))
            case .cpu: body.append(twoColumns(inner, "Battery", chassisText, "", ""))
            }
            body.append(twoColumns(inner, "Fans", fansText, "Power", powerText))
            body.append(twoColumns(inner, "Thermal", thermalText, "Cores", "\(snapshot.workers)"))
            body.append(twoColumns(inner, "Time left", timeLeftText, "Session", sessionText))
            body.append("")
            body.append(TextLayout.truncate(noteText, to: inner, ellipsis: "…"))

            var lines = [topBorder(width)]
            lines += body.map { dim("│") + " " + TextLayout.padRight($0, to: inner) + " " + dim("│") }
            lines.append(dim("╰" + String(repeating: "─", count: width - 2) + "╯"))
            lines.append(footer(width))
            return lines
        }

        private func topBorder(_ width: Int) -> String {
            let left = dim("╭─ ") + bold("Sahara") + " "
            // Drop detail from the left of the title until it fits.
            let candidates = [
                [snapshot.mode.rawValue, label, stateText], [label, stateText], [stateText],
            ]
            var right = ""
            var fill = 1
            for parts in candidates {
                right = " " + parts.joined(separator: dim(" · ")) + dim(" ─╮")
                fill = width - TextLayout.width(left) - TextLayout.width(right)
                if fill >= 1 { break }
            }
            fill = max(fill, 1)
            return left + dim(String(repeating: "─", count: fill)) + right
        }

        private func twoColumns(_ inner: Int, _ l1: String, _ v1: String, _ l2: String, _ v2: String) -> String {
            let half = inner / 2
            let left = TextLayout.padRight(dim(TextLayout.padRight(l1, to: leftLabelWidth)) + v1, to: half)
            let right = dim(TextLayout.padRight(l2, to: rightLabelWidth)) + v2
            return left + right
        }

        private func historyRows(_ inner: Int) -> [String] {
            let indent = leftLabelWidth
            let graphWidth = inner - indent
            let recent = Array(snapshot.history.suffix(graphWidth))
            // The chassis moves by a degree or two; don't let noise look dramatic.
            let span = snapshot.mode == .chassis ? 2.0 : 5.0
            let graph = Sparkline.render(recent, width: graphWidth, minimumSpan: span)
            let colour = recent.last.map { targetColour($0) } ?? 2
            let graphRow = dim(TextLayout.padRight("History", to: indent)) + terminal.paint(graph, colour)

            guard let low = recent.min(), let high = recent.max() else {
                return [graphRow, ""]
            }
            let caption = "last \(recent.count) s"
            let range = "\(Format.celsius(low)) – \(Format.celsius(high))"
            let gap = max(graphWidth - caption.count - range.count, 1)
            return [
                graphRow,
                String(repeating: " ", count: indent) + dim(caption + String(repeating: " ", count: gap) + range),
            ]
        }

        private func effortRow(_ inner: Int) -> String {
            let duty = snapshot.isPaused ? 0 : (snapshot.report?.duty ?? 0)
            let percent = TextLayout.padLeft("\(Int((duty * 100).rounded()))%", to: 5)
            let gaugeWidth = inner - leftLabelWidth - TextLayout.width(percent)
            let filled = Int((min(max(duty, 0), 1) * Double(gaugeWidth)).rounded())
            let bar = String(repeating: "█", count: filled)
            let rest = String(repeating: "░", count: gaugeWidth - filled)
            let barColour = snapshot.isPaused ? 2 : 33
            return dim(TextLayout.padRight("Effort", to: leftLabelWidth)) + terminal.paint(bar, barColour) + dim(rest)
                + percent
        }

        // MARK: Compact layout

        func compact(width: Int) -> [String] {
            var lines = [bold("Sahara") + " " + snapshot.mode.rawValue + " " + label + " " + stateText, ""]
            let effort = "\(Int(((snapshot.isPaused ? 0 : snapshot.report?.duty ?? 0) * 100).rounded()))%"
            let primary: (String, String) = snapshot.mode == .chassis ? ("Chassis", chassisText) : ("CPU", cpuText)
            let secondary: (String, String) = snapshot.mode == .chassis ? ("CPU", cpuText) : ("Battery", chassisText)
            let rows: [(String, String)] = [
                primary, ("Target", Format.celsius(snapshot.target)), ("Effort", effort), secondary,
                ("Fans", fansText), ("Thermal", thermalText), ("Left", timeLeftText),
            ]
            lines += rows.map { dim(TextLayout.padRight($0.0, to: 8)) + $0.1 }
            lines.append(TextLayout.truncate(noteText, to: width, ellipsis: "…"))
            lines.append(dim(compactHints(width)))
            return lines.map { TextLayout.truncate($0, to: width) }
        }

        /// Key hints for narrow terminals; the way to quit is always shown.
        private func compactHints(_ width: Int) -> String {
            let tiers = ["↑↓ target  1-3 preset  p pause  q quit", "↑↓  1-3  p pause  q quit", "q quit"]
            return tiers.first { $0.count <= width } ?? "q"
        }

        // MARK: Shared pieces

        private var label: String { Dashboard.label(forTarget: snapshot.target, mode: snapshot.mode) }

        private var stateText: String {
            if snapshot.isStopping { return dim("stopping") }
            if snapshot.isPaused { return terminal.paint("paused", 33) }
            return terminal.paint("running", 32)
        }

        private var cpuText: String {
            guard let cpu = snapshot.report?.readings.cpuCelsius else { return dim("--") }
            // In cpu mode the CPU is what's being steered, so colour it against the target.
            return snapshot.mode == .cpu ? terminal.paint(Format.celsius(cpu), targetColour(cpu)) : Format.celsius(cpu)
        }

        /// Battery temperature: the chassis reading.
        private var chassisText: String {
            guard let chassis = snapshot.report?.readings.batteryCelsius else { return dim("--") }
            return snapshot.mode == .chassis
                ? terminal.paint(Format.celsius(chassis), targetColour(chassis)) : Format.celsius(chassis)
        }

        private var aimText: String {
            guard let report = snapshot.report else { return dim("--") }
            return Format.celsius(report.aimCelsius)
        }

        private var fansText: String {
            guard let fans = snapshot.report?.readings.fans else { return dim("--") }
            guard let rpm = fans.fastestRPM else { return dim("none") }
            guard rpm > 0 else { return terminal.paint("off", 32) }
            let text = "\(Int(rpm.rounded())) rpm"
            let busy = ChassisController().fansAreLimiting(fans.load)
            return busy ? terminal.paint(text, 33) : text
        }

        private var powerText: String {
            guard let power = snapshot.report?.readings.power else { return dim("--") }
            let source = power.isOnAC ? "AC" : "Battery"
            return power.batteryPercent.map { "\(source) \($0)%" } ?? source
        }

        private var thermalText: String {
            guard let level = snapshot.report?.readings.thermalLevel else { return dim("--") }
            switch level {
            case .nominal: return terminal.paint("nominal", 32)
            case .fair: return terminal.paint("fair", 33)
            case .serious, .critical: return terminal.paint(level.description, 31)
            }
        }

        private var timeLeftText: String {
            guard let report = snapshot.report else { return dim("--") }
            return bold(Format.clock(report.remaining))
        }

        private var sessionText: String {
            guard let report = snapshot.report else { return dim("--") }
            return Format.clock(report.duration)
        }

        private var noteText: String {
            if let warning = snapshot.report?.warning {
                return terminal.paint("Note: " + warning, 33)
            }
            if let message = snapshot.message {
                return terminal.paint(message, 36)
            }
            return ""
        }

        private func footer(_ width: Int) -> String {
            let full: [(String, String)] = [
                ("↑↓", "target"), ("1", "cozy"), ("2", "warm"), ("3", "toasty"), ("p", "pause"), ("q", "quit"),
            ]
            let compact: [(String, String)] = [("↑↓", "target"), ("1-3", "preset"), ("p", "pause"), ("q", "quit")]
            func join(_ keys: [(String, String)]) -> String {
                "  " + keys.map { bold($0.0) + " " + dim($0.1) }.joined(separator: "   ")
            }
            let line = join(full)
            return TextLayout.width(line) <= width ? line : TextLayout.truncate(join(compact), to: width)
        }

        /// Cyan while well below target, yellow near it, red above it. The chassis
        /// moves slowly, so its bands are narrower.
        private func targetColour(_ celsius: Double) -> Int {
            let (below, above) = snapshot.mode == .chassis ? (2.0, 0.5) : (5.0, 2.0)
            return celsius < snapshot.target - below ? 36 : (celsius <= snapshot.target + above ? 33 : 31)
        }
    }
}
